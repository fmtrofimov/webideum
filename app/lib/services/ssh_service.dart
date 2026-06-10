import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'package:ffi/ffi.dart';
import '../models/file_node.dart';

typedef IdeumConnectC = Int64 Function(
  Pointer<Utf8> host, Uint16 port,
  Pointer<Utf8> user, Uint8 authType,
  Pointer<Utf8> creds,
);

typedef IdeumConnectDart = int Function(
  Pointer<Utf8> host, int port,
  Pointer<Utf8> user, int authType,
  Pointer<Utf8> creds,
);

typedef IdeumListDirC = Pointer<Utf8> Function(
  Int64 sessionId, Pointer<Utf8> path,
);

typedef IdeumListDirDart = Pointer<Utf8> Function(
  int sessionId, Pointer<Utf8> path,
);

typedef IdeumReadFileC = Pointer<Utf8> Function(
  Int64 sessionId, Pointer<Utf8> path,
);

typedef IdeumReadFileDart = Pointer<Utf8> Function(
  int sessionId, Pointer<Utf8> path,
);

typedef IdeumWriteFileC = Bool Function(
  Int64 sessionId, Pointer<Utf8> path, Pointer<Utf8> content,
);

typedef IdeumWriteFileDart = bool Function(
  int sessionId, Pointer<Utf8> path, Pointer<Utf8> content,
);

typedef IdeumCreateDirC = Bool Function(Int64 sessionId, Pointer<Utf8> path);
typedef IdeumCreateDirDart = bool Function(int sessionId, Pointer<Utf8> path);

typedef IdeumRenameC = Bool Function(Int64 sessionId, Pointer<Utf8> oldPath, Pointer<Utf8> newPath);
typedef IdeumRenameDart = bool Function(int sessionId, Pointer<Utf8> oldPath, Pointer<Utf8> newPath);

typedef IdeumRemoveC = Bool Function(Int64 sessionId, Pointer<Utf8> path);
typedef IdeumRemoveDart = bool Function(int sessionId, Pointer<Utf8> path);

typedef IdeumDisconnectC = Void Function(Int64 sessionId);
typedef IdeumDisconnectDart = void Function(int sessionId);

typedef IdeumFreeStringC = Void Function(Pointer<Utf8> s);
typedef IdeumFreeStringDart = void Function(Pointer<Utf8> s);

class SshService {
  static SshService? _instance;
  static SshService get instance => _instance ??= SshService._();

  DynamicLibrary? _lib;
  IdeumConnectDart? _connect;
  IdeumListDirDart? _listDir;
  IdeumReadFileDart? _readFile;
  IdeumWriteFileDart? _writeFile;
  IdeumCreateDirDart? _createDir;
  IdeumRenameDart? _rename;
  IdeumRemoveDart? _remove;
  IdeumDisconnectDart? _disconnect;
  IdeumFreeStringDart? _freeString;

  SshService._();

  void _ensureLoaded() {
    if (_lib != null) return;
    _lib = _loadLibrary();
    _connect = _lib!.lookupFunction<IdeumConnectC, IdeumConnectDart>('ideum_connect');
    _listDir = _lib!.lookupFunction<IdeumListDirC, IdeumListDirDart>('ideum_list_dir');
    _readFile = _lib!.lookupFunction<IdeumReadFileC, IdeumReadFileDart>('ideum_read_file');
    _writeFile = _lib!.lookupFunction<IdeumWriteFileC, IdeumWriteFileDart>('ideum_write_file');
    _createDir = _lib!.lookupFunction<IdeumCreateDirC, IdeumCreateDirDart>('ideum_create_dir');
    _rename = _lib!.lookupFunction<IdeumRenameC, IdeumRenameDart>('ideum_rename');
    _remove = _lib!.lookupFunction<IdeumRemoveC, IdeumRemoveDart>('ideum_remove');
    _disconnect = _lib!.lookupFunction<IdeumDisconnectC, IdeumDisconnectDart>('ideum_disconnect');
    _freeString = _lib!.lookupFunction<IdeumFreeStringC, IdeumFreeStringDart>('ideum_free_string');
  }

  DynamicLibrary _loadLibrary() {
    final errors = <String>[];

    final candidates = <String>{
      // Development: relative to the running app directory
      '../ssh_core/target/release/libssh_core.dylib',
      '../ssh_core/target/debug/libssh_core.dylib',
      // Development: from macos/Frameworks (via build script)
      'macos/Frameworks/libssh_core.dylib',
    };

    for (final path in candidates) {
      final file = File(path);
      if (file.existsSync()) {
        try {
          return DynamicLibrary.open(file.absolute.path);
        } catch (e) {
          errors.add('$path: $e');
        }
      } else {
        errors.add('$path: not found');
      }
    }

    throw Exception(
      'ssh_core library not found. Searched:\n${errors.join('\n')}',
    );
  }

  int connect(String host, int port, String user, int authType, String? creds) {
    _ensureLoaded();
    final hostPtr = host.toNativeUtf8();
    final userPtr = user.toNativeUtf8();
    final credsPtr = (creds ?? '').toNativeUtf8();
    try {
      return _connect!(hostPtr, port, userPtr, authType, credsPtr);
    } finally {
      calloc.free(hostPtr);
      calloc.free(userPtr);
      calloc.free(credsPtr);
    }
  }

  List<FileNode> listDir(int sessionId, String path) {
    _ensureLoaded();
    final pathPtr = path.toNativeUtf8();
    try {
      final resultPtr = _listDir!(sessionId, pathPtr);
      final resultStr = resultPtr.toDartString();
      _freeString!(resultPtr);
      final json = jsonDecode(resultStr) as Map<String, dynamic>;
      if (json['ok'] != true) {
        throw Exception(json['error'] ?? 'Unknown error');
      }
      final data = json['data'] as List;
      return data.map((e) => FileNode.fromJson(e as Map<String, dynamic>)).toList();
    } finally {
      calloc.free(pathPtr);
    }
  }

  String readFile(int sessionId, String path) {
    _ensureLoaded();
    final pathPtr = path.toNativeUtf8();
    try {
      final resultPtr = _readFile!(sessionId, pathPtr);
      final resultStr = resultPtr.toDartString();
      _freeString!(resultPtr);
      final json = jsonDecode(resultStr) as Map<String, dynamic>;
      if (json['ok'] != true) {
        throw Exception(json['error'] ?? 'Unknown error');
      }
      return json['data'] as String;
    } finally {
      calloc.free(pathPtr);
    }
  }

  bool writeFile(int sessionId, String path, String content) {
    _ensureLoaded();
    final pathPtr = path.toNativeUtf8();
    final contentPtr = content.toNativeUtf8();
    try {
      return _writeFile!(sessionId, pathPtr, contentPtr);
    } finally {
      calloc.free(pathPtr);
      calloc.free(contentPtr);
    }
  }

  bool createDir(int sessionId, String path) {
    _ensureLoaded();
    final pathPtr = path.toNativeUtf8();
    try {
      return _createDir!(sessionId, pathPtr);
    } finally {
      calloc.free(pathPtr);
    }
  }

  bool rename(int sessionId, String oldPath, String newPath) {
    _ensureLoaded();
    final oldPtr = oldPath.toNativeUtf8();
    final newPtr = newPath.toNativeUtf8();
    try {
      return _rename!(sessionId, oldPtr, newPtr);
    } finally {
      calloc.free(oldPtr);
      calloc.free(newPtr);
    }
  }

  bool remove(int sessionId, String path) {
    _ensureLoaded();
    final pathPtr = path.toNativeUtf8();
    try {
      return _remove!(sessionId, pathPtr);
    } finally {
      calloc.free(pathPtr);
    }
  }

  void disconnect(int sessionId) {
    _ensureLoaded();
    _disconnect!(sessionId);
  }
}
