import '../models/file_node.dart';

abstract class FileSystem {
  bool get isConnected;
  String get currentPath;
  String get label;

  Future<List<FileNode>> listDir(String path);
  Future<String> readFile(String path);
  Future<bool> writeFile(String path, String content);
  Future<bool> createFile(String path);
  Future<bool> createDirectory(String path);
  Future<bool> rename(String oldPath, String newPath);
  Future<bool> delete(String path);
  Future<bool> copy(String sourcePath, String destPath);
  Future<void> disconnect();
}
