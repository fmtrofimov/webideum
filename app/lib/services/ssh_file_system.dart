import 'dart:async';
import '../models/file_node.dart';
import '../models/project_config.dart';
import '../models/write_buffer.dart';
import 'cache_service.dart';
import 'file_system.dart';
import 'ssh_service.dart';

enum SshConnectionStatus { connected, offline, reconnecting }

class SshFileSystem extends FileSystem {
  final SshService _ssh;
  final CacheService _cache;
  int _sessionId = -1;
  String _currentPath;
  ProjectConfig? _config;
  SshConnectionStatus _status = SshConnectionStatus.connected;
  final List<BufferedWrite> _pendingWrites = [];
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  bool _disposed = false;

  final _statusController = StreamController<SshConnectionStatus>.broadcast();
  Stream<SshConnectionStatus> get statusStream => _statusController.stream;

  SshFileSystem({String path = '/'})
      : _ssh = SshService.instance,
        _cache = CacheService.instance,
        _currentPath = path;

  @override
  bool get isConnected => _sessionId >= 0 && _status == SshConnectionStatus.connected;

  SshConnectionStatus get connectionStatus => _status;
  List<BufferedWrite> get pendingWrites => List.unmodifiable(_pendingWrites);
  int get pendingWritesCount => _pendingWrites.length;

  @override
  String get currentPath => _currentPath;

  @override
  String get label => _config?.host ?? 'SSH';

  Future<void> connect(ProjectConfig config) async {
    _sessionId = _ssh.connect(
      config.host, config.port, config.user,
      config.authType, config.credentials,
    );
    if (_sessionId < 0) {
      throw Exception('Failed to connect to ${config.host}');
    }
    _config = config;
    _currentPath = config.remotePath;
    _status = SshConnectionStatus.connected;
    _reconnectAttempts = 0;
    _statusController.add(_status);
  }

  @override
  Future<List<FileNode>> listDir(String path) async {
    _ensureConnected();
    try {
      return _ssh.listDir(_sessionId, path);
    } catch (e) {
      _markOffline();
      rethrow;
    }
  }

  @override
  Future<String> readFile(String path) async {
    _ensureConnected();
    return _ssh.readFile(_sessionId, path);
  }

  @override
  Future<bool> writeFile(String path, String content) async {
    if (_status == SshConnectionStatus.offline) {
      _pendingWrites.add(BufferedWrite(
        path: path,
        content: content,
        timestamp: DateTime.now(),
      ));
      return true;
    }
    _ensureConnected();
    try {
      final ok = _ssh.writeFile(_sessionId, path, content);
      if (ok) {
        await _cache.cacheFile(projectId, path, content);
      }
      return ok;
    } catch (e) {
      _pendingWrites.add(BufferedWrite(
        path: path,
        content: content,
        timestamp: DateTime.now(),
      ));
      _markOffline();
      return true;
    }
  }

  @override
  Future<bool> createFile(String path) async {
    _ensureConnected();
    try {
      return _ssh.writeFile(_sessionId, path, '');
    } catch (e) {
      _markOffline();
      return false;
    }
  }

  @override
  Future<bool> createDirectory(String path) async {
    _ensureConnected();
    try {
      return _ssh.createDir(_sessionId, path);
    } catch (e) {
      _markOffline();
      return false;
    }
  }

  @override
  Future<bool> rename(String oldPath, String newPath) async {
    _ensureConnected();
    try {
      return _ssh.rename(_sessionId, oldPath, newPath);
    } catch (e) {
      _markOffline();
      return false;
    }
  }

  @override
  Future<bool> delete(String path) async {
    _ensureConnected();
    try {
      return _ssh.remove(_sessionId, path);
    } catch (e) {
      _markOffline();
      return false;
    }
  }

  @override
  Future<bool> copy(String sourcePath, String destPath) async {
    _ensureConnected();
    try {
      final content = _ssh.readFile(_sessionId, sourcePath);
      return _ssh.writeFile(_sessionId, destPath, content);
    } catch (e) {
      _markOffline();
      return false;
    }
  }

  Future<void> flushPendingWrites() async {
    if (_sessionId < 0 || _status != SshConnectionStatus.connected) return;
    final writes = List<BufferedWrite>.from(_pendingWrites);
    _pendingWrites.clear();
    for (final w in writes) {
      try {
        _ssh.writeFile(_sessionId, w.path, w.content);
      } catch (_) {
        _pendingWrites.insert(0, w);
        rethrow;
      }
    }
  }

  @override
  Future<void> disconnect() async {
    _disposed = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    if (_sessionId >= 0) {
      _ssh.disconnect(_sessionId);
      _sessionId = -1;
    }
    _config = null;
    _status = SshConnectionStatus.connected;
    _pendingWrites.clear();
    _reconnectAttempts = 0;
  }

  void changeDirectory(String path) {
    _currentPath = path;
  }

  String get projectId {
    if (_config == null) return 'unknown';
    return '${_config!.host}:${_config!.port}:${_config!.remotePath}';
  }

  void _ensureConnected() {
    if (_sessionId < 0) throw Exception('SSH not connected');
  }

  void _markOffline() {
    if (_status == SshConnectionStatus.offline) return;
    _status = SshConnectionStatus.offline;
    _statusController.add(_status);
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_disposed || _config == null) return;
    _reconnectTimer?.cancel();
    final delay = Duration(
      seconds: (_reconnectAttempts + 1) * 2,
    );
    _reconnectTimer = Timer(delay, _tryReconnect);
  }

  Future<void> _tryReconnect() async {
    if (_disposed || _config == null) return;
    _status = SshConnectionStatus.reconnecting;
    _statusController.add(_status);
    try {
      final newId = _ssh.connect(
        _config!.host, _config!.port, _config!.user,
        _config!.authType, _config!.credentials,
      );
      if (newId >= 0) {
        _ssh.disconnect(_sessionId);
        _sessionId = newId;
        _reconnectAttempts = 0;
        _status = SshConnectionStatus.connected;
        _statusController.add(_status);
        await flushPendingWrites();
        return;
      }
    } catch (_) {}
    _reconnectAttempts++;
    _status = SshConnectionStatus.offline;
    _statusController.add(_status);
    _scheduleReconnect();
  }

  void dispose() {
    _disposed = true;
    _reconnectTimer?.cancel();
    _statusController.close();
  }
}
