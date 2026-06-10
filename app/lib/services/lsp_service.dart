import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

class LspDiagnostic {
  final String severity;
  final String message;
  final int line;
  final int column;
  final int endLine;
  final int endColumn;
  final String filePath;

  const LspDiagnostic({
    required this.severity,
    required this.message,
    required this.line,
    required this.column,
    required this.endLine,
    required this.endColumn,
    required this.filePath,
  });
}

class LspFileDiagnostics {
  final String filePath;
  final List<LspDiagnostic> diagnostics;

  const LspFileDiagnostics({
    required this.filePath,
    required this.diagnostics,
  });
}

class _LspServer {
  final String languageId;
  final Process process;
  final StreamController<Map<String, dynamic>> _messages;
  int _nextId = 1;
  final Map<int, Completer<Map<String, dynamic>>> _pending = {};
  String? _buffer;
  int? _contentLength;

  _LspServer({
    required this.languageId,
    required this.process,
  }) : _messages = StreamController<Map<String, dynamic>>.broadcast() {
    process.stdout
        .transform(utf8.decoder)
        .listen(_handleData);
    process.stderr.transform(utf8.decoder).listen((data) {
      print('LSP Server [$languageId] stderr: $data');
    });
  }

  void _handleData(String data) {
    _buffer = (_buffer ?? '') + data;

    while (_buffer != null && _buffer!.isNotEmpty) {
      if (_contentLength == null) {
        final headerEndIndex = _buffer!.indexOf('\r\n\r\n');
        int actualHeaderEnd = headerEndIndex;
        int actualHeaderLength = 4;
        
        if (actualHeaderEnd == -1) {
          final lfLfIndex = _buffer!.indexOf('\n\n');
          if (lfLfIndex != -1) {
            actualHeaderEnd = lfLfIndex;
            actualHeaderLength = 2;
          }
        }
        
        if (actualHeaderEnd == -1) break;
        
        final headersString = _buffer!.substring(0, actualHeaderEnd);
        final lengthMatch = RegExp(r'Content-Length:\s*(\d+)', caseSensitive: false)
            .firstMatch(headersString);
            
        if (lengthMatch == null) {
          // Discard invalid header block to avoid getting stuck
          _buffer = _buffer!.substring(actualHeaderEnd + actualHeaderLength);
          continue;
        }
        
        _contentLength = int.parse(lengthMatch.group(1)!);
        _buffer = _buffer!.substring(actualHeaderEnd + actualHeaderLength);
      }

      if (_buffer!.length < _contentLength!) break;

      final rawJson = _buffer!.substring(0, _contentLength!);
      _buffer = _buffer!.substring(_contentLength!);
      _contentLength = null;

      try {
        final msg = jsonDecode(rawJson) as Map<String, dynamic>;
        _handleMessage(msg);
      } catch (_) {}
    }
  }

  void _handleMessage(Map<String, dynamic> msg) {
    if (msg.containsKey('method')) {
      print('LSP Server [$languageId] Notification/Request: ${msg['method']}');
    }
    if (msg.containsKey('error')) {
      print('LSP Server [$languageId] Error message: ${msg['error']}');
    }
    if (msg.containsKey('id')) {
      final id = msg['id'] as int;
      final completer = _pending.remove(id);
      completer?.complete(msg);
    }
    _messages.add(msg);
  }

  Future<Map<String, dynamic>> sendRequest(
    String method,
    Map<String, dynamic> params,
  ) async {
    final id = _nextId++;
    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;
    _send({'jsonrpc': '2.0', 'id': id, 'method': method, 'params': params});
    return completer.future;
  }

  void sendNotification(String method, Map<String, dynamic> params) {
    _send({'jsonrpc': '2.0', 'method': method, 'params': params});
  }

  void _send(Map<String, dynamic> msg) {
    final raw = jsonEncode(msg);
    print('LSP Server [$languageId] sending: $raw');
    // Content-Length MUST be the UTF-8 byte count, not the Dart string length.
    // Multi-byte chars (Cyrillic, CJK, emoji) are 1 Dart char but 2-4 UTF-8 bytes.
    final bodyBytes = utf8.encode(raw);
    final header = 'Content-Length: ${bodyBytes.length}\r\n\r\n';
    process.stdin.write(header);
    process.stdin.add(bodyBytes);
  }

  Stream<Map<String, dynamic>> get messages => _messages.stream;

  Future<void> shutdown() async {
    try {
      await sendRequest('shutdown', {}).timeout(const Duration(seconds: 2));
    } catch (_) {}
    try {
      sendNotification('exit', {});
      process.stdin.close();
    } catch (_) {}
  }

  void close() {
    _messages.close();
  }
}

class LspService {
  static LspService? _instance;
  static LspService get instance => _instance ??= LspService._();

  /// Call this to force recreation of the singleton (e.g. on hot restart).
  static void resetInstance() {
    _instance?._disposeSync();
    _instance = null;
  }

  final Map<String, _LspServer> _servers = {};
  final Map<String, String> _fileServerMap = {};
  final Map<String, Future<_LspServer?>> _serverInitFutures = {};
  final Set<String> _openFiles = {};
  final StreamController<LspFileDiagnostics> _diagnosticsController =
      StreamController<LspFileDiagnostics>.broadcast();

  LspService._();

  Stream<LspFileDiagnostics> get diagnostics => _diagnosticsController.stream;

  void _disposeSync() {
    for (final server in _servers.values) {
      try { server.close(); } catch (_) {}
    }
    _servers.clear();
    _fileServerMap.clear();
    _serverInitFutures.clear();
    _openFiles.clear();
    _diagnosticsController.close();
  }

  static const _serverCommands = {
    'dart': 'dart language-server --protocol=lsp',
    'javascript': 'typescript-language-server --stdio',
    'typescript': 'typescript-language-server --stdio',
    'python': 'pylsp',
    'rust': 'rust-analyzer',
    'go': 'gopls',
    'php': 'intelephense --stdio',
  };

  String? _localLspDir;
  bool _isInstallingPython = false;
  bool _isInstallingNode = false;

  Future<void> _initLocalLspDir() async {
    if (_localLspDir != null) return;
    try {
      final appSupport = await getApplicationSupportDirectory();
      _localLspDir = '${appSupport.path}/lsp';
      await Directory(_localLspDir!).create(recursive: true);
    } catch (_) {}
  }

  Future<String?> _getServerPath(String lang) async {
    await _initLocalLspDir();
    final localDir = _localLspDir;
    
    if (localDir != null) {
      if (lang == 'python') {
        final localBinary = '$localDir/python/venv/bin/pylsp';
        if (await File(localBinary).exists()) {
          return localBinary;
        }
      } else if (lang == 'javascript' || lang == 'typescript' || lang == 'php') {
        final localNodeDir = '$localDir/node';
        final binaryName = (lang == 'php') ? 'intelephense' : 'typescript-language-server';
        final localBinary = '$localNodeDir/node_modules/.bin/$binaryName';
        if (await File(localBinary).exists()) {
          return localBinary;
        }
      }
    }
    
    final globalCmd = _serverCommands[lang];
    if (globalCmd == null) return null;
    final binaryName = globalCmd.split(' ')[0];
    
    try {
      final check = await Process.run('which', [binaryName]);
      if (check.exitCode == 0) {
        return binaryName;
      }
    } catch (_) {}
    
    _triggerLocalInstall(lang);
    return null;
  }

  void _triggerLocalInstall(String lang) {
    if (lang == 'python') {
      if (_isInstallingPython) return;
      _isInstallingPython = true;
      _installPythonLsp();
    } else if (lang == 'javascript' || lang == 'typescript' || lang == 'php') {
      if (_isInstallingNode) return;
      _isInstallingNode = true;
      _installNodeLsp();
    }
  }

  Future<void> _installPythonLsp() async {
    final localDir = _localLspDir;
    if (localDir == null) {
      _isInstallingPython = false;
      return;
    }
    
    print('LSP Service: Starting background installation of Python LSP (pylsp)...');
    try {
      final pythonPath = '$localDir/python';
      await Directory(pythonPath).create(recursive: true);
      
      print('LSP Service: Creating virtual environment in $pythonPath...');
      final venvResult = await Process.run('python3', ['-m', 'venv', 'venv'], workingDirectory: pythonPath);
      if (venvResult.exitCode != 0) {
        print('LSP Service: Failed to create venv for Python LSP. Stderr: ${venvResult.stderr}');
        _isInstallingPython = false;
        return;
      }
      
      print('LSP Service: Installing python-lsp-server, pyflakes, pycodestyle via pip...');
      final pipResult = await Process.run('./venv/bin/pip', ['install', 'python-lsp-server', 'pyflakes', 'pycodestyle'], workingDirectory: pythonPath);
      if (pipResult.exitCode != 0) {
        print('LSP Service: Failed to install python-lsp-server. Stderr: ${pipResult.stderr}');
        _isInstallingPython = false;
        return;
      }
      
      print('LSP Service: Python LSP (pylsp) installed successfully in $pythonPath/venv/bin/pylsp!');
      _isInstallingPython = false;
      _retryOpenTabsForLanguage('python');
    } catch (e) {
      print('LSP Service: Error installing Python LSP: $e');
      _isInstallingPython = false;
    }
  }

  Future<void> _installNodeLsp() async {
    final localDir = _localLspDir;
    if (localDir == null) {
      _isInstallingNode = false;
      return;
    }
    
    print('LSP Service: Starting background installation of Node LSP servers (intelephense, typescript-language-server)...');
    try {
      final nodePath = '$localDir/node';
      await Directory(nodePath).create(recursive: true);
      
      final packageJson = File('$nodePath/package.json');
      if (!await packageJson.exists()) {
        await Process.run('npm', ['init', '-y'], workingDirectory: nodePath);
      }
      
      print('LSP Service: Running npm install for typescript-language-server and intelephense...');
      final npmResult = await Process.run(
        'npm', 
        ['install', 'typescript-language-server', 'typescript', 'intelephense'], 
        workingDirectory: nodePath
      );
      if (npmResult.exitCode != 0) {
        print('LSP Service: npm install failed. Stderr: ${npmResult.stderr}');
        _isInstallingNode = false;
        return;
      }
      
      print('LSP Service: Node LSP servers installed successfully in $nodePath/node_modules/.bin!');
      _isInstallingNode = false;
      
      _retryOpenTabsForLanguage('javascript');
      _retryOpenTabsForLanguage('typescript');
      _retryOpenTabsForLanguage('php');
    } catch (e) {
      print('LSP Service: Error installing Node LSP servers: $e');
      _isInstallingNode = false;
    }
  }

  void _retryOpenTabsForLanguage(String lang) {
    final filesToReopen = <String>[];
    _fileServerMap.forEach((path, fileLang) {
      if (fileLang == lang) {
        filesToReopen.add(path);
      }
    });
    
    for (final path in filesToReopen) {
      openFile(path);
    }
  }

  String? _languageForFile(String filePath) {
    final ext = filePath.contains('.')
        ? filePath.split('.').last.toLowerCase()
        : '';
    switch (ext) {
      case 'dart': return 'dart';
      case 'js': case 'jsx': return 'javascript';
      case 'ts': case 'tsx': return 'typescript';
      case 'py': return 'python';
      case 'rs': return 'rust';
      case 'go': return 'go';
      case 'php': return 'php';
      default: return null;
    }
  }

  Future<_LspServer?> _getServer(String filePath) async {
    final lang = _languageForFile(filePath);
    if (lang == null) return null;

    if (_servers.containsKey(lang)) return _servers[lang]!;

    if (_serverInitFutures.containsKey(lang)) {
      return _serverInitFutures[lang]!;
    }

    final completer = Completer<_LspServer?>();
    _serverInitFutures[lang] = completer.future;

    try {
      final server = await _initServer(lang);
      if (server != null) {
        _servers[lang] = server;
      }
      completer.complete(server);
      return server;
    } catch (e) {
      completer.complete(null);
      return null;
    } finally {
      _serverInitFutures.remove(lang);
    }
  }

  Future<_LspServer?> _initServer(String lang) async {
    final binaryPath = await _getServerPath(lang);
    if (binaryPath == null) return null;

    final globalCmd = _serverCommands[lang];
    if (globalCmd == null) return null;
    final cmdParts = globalCmd.split(' ');
    final parts = [binaryPath, ...cmdParts.sublist(1)];

    try {
      final process = await Process.start(parts[0], parts.sublist(1));
      final server = _LspServer(languageId: lang, process: process);

      // IMPORTANT: set up listener BEFORE initialize so no messages are missed.
      // Broadcast streams discard events that arrive before any listener is attached.
      print('[LSP DEBUG] Setting up messages listener for $lang');
      server.messages.listen((msg) {
        final method = msg['method'];
        print('[LSP DEBUG] <<< received msg method=$method id=${msg['id']} keys=${msg.keys.toList()}');
        if (method == 'textDocument/publishDiagnostics') {
          _handleDiagnostics(msg['params'] as Map<String, dynamic>);
        }
      });

      await server.sendRequest('initialize', {
        'processId': pid,
        'clientInfo': {'name': 'WebIdeum', 'version': '1.0.0'},
        'rootUri': null,
        'capabilities': {
          'textDocument': {
            'publishDiagnostics': {
              'relatedInformation': true,
            },
            'completion': {
              'completionItem': {'snippetSupport': false}
            },
            'formatting': {'dynamicRegistration': false},
            'definition': {'dynamicRegistration': false},
          },
          'workspace': {
            'didChangeConfiguration': {'dynamicRegistration': true},
          },
        },
      });
      server.sendNotification('initialized', {});

      // Only enable pyflakes (execution errors). Disable pycodestyle (style-only).
      if (lang == 'python') {
        server.sendNotification('workspace/didChangeConfiguration', {
          'settings': {
            'pylsp': {
              'plugins': {
                'pyflakes': {'enabled': true},
                'pycodestyle': {'enabled': false},
                'mccabe': {'enabled': false},
                'pylint': {'enabled': false},
                'autopep8': {'enabled': false},
                'yapf': {'enabled': false},
                'rope_autoimport': {'enabled': false},
              },
            },
          },
        });
      }

      // Clear any previously tracked open files since we have a fresh server instance
      _openFiles.removeWhere((path) => _languageForFile(path) == lang);

      return server;
    } catch (e) {
      print('LSP Service: Failed to start Language Server for "$lang" using command "${parts.join(' ')}". Error: $e');
      return null;
    }
  }

  void _handleDiagnostics(Map<String, dynamic> params) {
    final uri = params['uri'] as String;
    final fileUri = Uri.parse(uri);
    final filePath = fileUri.toFilePath(windows: false);
    final diagnostics = params['diagnostics'] as List;

    print('[LSP DEBUG] _handleDiagnostics: filePath=$filePath count=${diagnostics.length}');

    final fileDiagnostics = <LspDiagnostic>[];
    for (final d in diagnostics) {
      final range = d['range'] as Map<String, dynamic>;
      final start = range['start'] as Map<String, dynamic>;
      final end = range['end'] as Map<String, dynamic>;
      final sev = d['severity'] as int? ?? 1;

      fileDiagnostics.add(LspDiagnostic(
        severity: sev == 1 ? 'Error' : 'Warning',
        message: d['message'] as String,
        line: (start['line'] as int) + 1,
        column: (start['character'] as int) + 1,
        endLine: (end['line'] as int) + 1,
        endColumn: (end['character'] as int) + 1,
        filePath: filePath,
      ));
      print('[LSP DEBUG]   diag: line=${start['line']+1} msg=${d['message']}');
    }

    print('[LSP DEBUG] Adding to stream: ${fileDiagnostics.length} diagnostics');
    _diagnosticsController.add(LspFileDiagnostics(
      filePath: filePath,
      diagnostics: fileDiagnostics,
    ));
  }

  Future<void> openFile(String filePath, {String? content}) async {
    final lang = _languageForFile(filePath);
    if (lang != null) {
      _fileServerMap[filePath] = lang;
    }

    final server = await _getServer(filePath);
    if (server == null) return;

    if (_openFiles.contains(filePath)) {
      return;
    }
    _openFiles.add(filePath);

    final uri = Uri.file(filePath).toString();
    
    String fileContent = content ?? '';
    if (content == null) {
      try {
        final file = File(filePath);
        if (await file.exists()) {
          fileContent = await file.readAsString();
        }
      } catch (_) {}
    }

    server.sendNotification('textDocument/didOpen', {
      'textDocument': {
        'uri': uri,
        'languageId': lang ?? 'plaintext',
        'version': 1,
        'text': fileContent,
      },
    });
  }

  Future<void> updateFile(String filePath, String content, int version) async {
    final lang = _fileServerMap[filePath];
    if (lang == null || !_servers.containsKey(lang)) return;

    if (!_openFiles.contains(filePath)) {
      await openFile(filePath, content: content);
      return;
    }

    final uri = Uri.file(filePath).toString();
    _servers[lang]!.sendNotification('textDocument/didChange', {
      'textDocument': {
        'uri': uri,
        'version': version,
      },
      'contentChanges': [
        {'text': content},
      ],
    });
  }

  Future<List<Map<String, dynamic>>> complete(
    String filePath,
    String content,
    int line,
    int column,
  ) async {
    final server = await _getServer(filePath);
    if (server == null) return [];

    final uri = Uri.file(filePath).toString();
    try {
      final result = await server.sendRequest('textDocument/completion', {
        'textDocument': {'uri': uri},
        'position': {'line': line - 1, 'character': column - 1},
        'context': {
          'triggerKind': 1,
        },
      });
      final data = result['result'];
      if (data is List) return data.cast<Map<String, dynamic>>();
      if (data is Map && data.containsKey('items')) {
        return (data['items'] as List).cast<Map<String, dynamic>>();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<Map<String, dynamic>?> goToDefinition(
    String filePath,
    int line,
    int column,
  ) async {
    final server = await _getServer(filePath);
    if (server == null) return null;

    final uri = Uri.file(filePath).toString();
    try {
      final result = await server.sendRequest('textDocument/definition', {
        'textDocument': {'uri': uri},
        'position': {'line': line - 1, 'character': column - 1},
      });
      return result['result'] as Map<String, dynamic>?;
    } catch (_) {
      return null;
    }
  }

  Future<String?> format(String filePath, String content) async {
    final server = await _getServer(filePath);
    if (server == null) return null;

    final uri = Uri.file(filePath).toString();
    try {
      final result = await server.sendRequest('textDocument/formatting', {
        'textDocument': {'uri': uri},
        'options': {'tabSize': 2, 'insertSpaces': true},
      });
      final edits = result['result'] as List?;
      if (edits == null || edits.isEmpty) return null;

      // Apply edits to the text
      var formatted = content;
      for (final edit in edits.reversed) {
        final range = edit['range'] as Map<String, dynamic>;
        final startLine = range['start']['line'] as int;
        final startChar = range['start']['character'] as int;
        final endLine = range['end']['line'] as int;
        final endChar = range['end']['character'] as int;
        final newText = edit['newText'] as String;

        if (startLine == endLine) {
          final lines = formatted.split('\n');
          final line = lines[startLine];
          final before = line.substring(0, startChar);
          final after = line.substring(endChar);
          lines[startLine] = before + newText + after;
          formatted = lines.join('\n');
        }
      }
      return formatted;
    } catch (_) {
      return null;
    }
  }

  Future<void> closeFile(String filePath) async {
    final lang = _fileServerMap.remove(filePath);
    _openFiles.remove(filePath);
    if (lang == null || !_servers.containsKey(lang)) return;

    final uri = Uri.file(filePath).toString();
    _servers[lang]!.sendNotification('textDocument/didClose', {
      'textDocument': {'uri': uri},
    });
  }

  Future<void> dispose() async {
    for (final server in _servers.values) {
      await server.shutdown();
      server.close();
    }
    _servers.clear();
    _fileServerMap.clear();
    _serverInitFutures.clear();
    _openFiles.clear();
    await _diagnosticsController.close();
  }
}
