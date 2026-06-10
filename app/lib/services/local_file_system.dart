import 'dart:io';
import '../models/file_node.dart';
import 'file_system.dart';

class LocalFileSystem extends FileSystem {
  String _currentPath;
  final Set<String> _binaryExtensions = {
    '.png', '.jpg', '.jpeg', '.gif', '.bmp', '.ico',
    '.pdf', '.doc', '.docx', '.xls', '.xlsx',
    '.zip', '.tar', '.gz', '.rar', '.7z',
    '.exe', '.dll', '.so', '.dylib', '.o',
    '.ttf', '.otf', '.woff', '.woff2', '.eot',
    '.mp3', '.mp4', '.avi', '.mov', '.wav', '.flac',
    '.DS_Store',
  };

  LocalFileSystem({String path = '/'}) : _currentPath = path;

  @override
  bool get isConnected => true;

  @override
  String get currentPath => _currentPath;

  @override
  String get label => 'Local';

  @override
  Future<List<FileNode>> listDir(String path) async {
    final dir = Directory(path);
    if (!await dir.exists()) {
      throw Exception('Directory not found: $path');
    }

    final entities = dir.listSync();
    final files = <FileNode>[];

    for (final entity in entities) {
      try {
        final stat = entity.statSync();
        final name = entityUri(entity.path);
        final ext = name.contains('.')
            ? '.${name.split('.').last.toLowerCase()}'
            : '';

        if (_binaryExtensions.contains(ext)) continue;
        if (name.startsWith('.')) continue;

        files.add(FileNode(
          name: name,
          path: entity.path,
          isDirectory: entity is Directory,
          size: stat.size,
          mtime: stat.modified.millisecondsSinceEpoch ~/ 1000,
        ));
      } catch (_) {}
    }

    files.sort((a, b) {
      if (a.isDirectory != b.isDirectory) {
        return b.isDirectory ? 1 : -1;
      }
      return a.name.compareTo(b.name);
    });

    return files;
  }

  @override
  Future<String> readFile(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      throw Exception('File not found: $path');
    }
    return await file.readAsString();
  }

  @override
  Future<bool> writeFile(String path, String content) async {
    try {
      final file = File(path);
      await file.writeAsString(content);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> createFile(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) return false;
      await file.create(recursive: true);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> createDirectory(String path) async {
    try {
      final dir = Directory(path);
      if (await dir.exists()) return false;
      await dir.create(recursive: true);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> rename(String oldPath, String newPath) async {
    try {
      final type = FileSystemEntity.typeSync(oldPath);
      if (type == FileSystemEntityType.notFound) return false;
      if (type == FileSystemEntityType.directory) {
        await Directory(oldPath).rename(newPath);
      } else {
        await File(oldPath).rename(newPath);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> delete(String path) async {
    try {
      final type = FileSystemEntity.typeSync(path);
      if (type == FileSystemEntityType.notFound) return false;
      if (type == FileSystemEntityType.directory) {
        await Directory(path).delete(recursive: true);
      } else {
        await File(path).delete();
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> copy(String sourcePath, String destPath) async {
    try {
      final sourceStat = FileSystemEntity.typeSync(sourcePath);
      if (sourceStat == FileSystemEntityType.notFound) return false;

      if (sourceStat == FileSystemEntityType.directory) {
        final destDir = Directory(destPath);
        await destDir.create(recursive: true);
        await for (final entity in Directory(sourcePath).list(recursive: true)) {
          final rel = entity.path.substring(sourcePath.length + 1);
          if (entity is File) {
            await entity.copy('$destPath/$rel');
          } else if (entity is Directory) {
            await Directory('$destPath/$rel').create(recursive: true);
          }
        }
      } else {
        await File(sourcePath).copy(destPath);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> disconnect() async {}

  void changeDirectory(String path) {
    _currentPath = path;
  }

  String entityUri(String path) {
    return path.split(Platform.pathSeparator).last;
  }
}
