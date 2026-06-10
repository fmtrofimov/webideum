import 'dart:io';
import 'package:path_provider/path_provider.dart';

class CacheService {
  static CacheService? _instance;
  static CacheService get instance => _instance ??= CacheService._();

  CacheService._();

  Future<Directory> _getCacheDir() async {
    final appDir = await getApplicationSupportDirectory();
    final cacheDir = Directory('${appDir.path}/cache');
    if (!await cacheDir.exists()) {
      await cacheDir.create(recursive: true);
    }
    return cacheDir;
  }

  Future<Directory> getProjectCacheDir(String projectId) async {
    final cacheDir = await _getCacheDir();
    final projectDir = Directory('${cacheDir.path}/$projectId');
    if (!await projectDir.exists()) {
      await projectDir.create(recursive: true);
    }
    return projectDir;
  }

  Future<String> getCachedContent(String projectId, String remotePath) async {
    final projectDir = await getProjectCacheDir(projectId);
    final file = File('${projectDir.path}$remotePath');
    if (await file.exists()) {
      return await file.readAsString();
    }
    throw Exception('File not in cache: $remotePath');
  }

  Future<void> cacheFile(String projectId, String remotePath, String content) async {
    final projectDir = await getProjectCacheDir(projectId);
    final file = File('${projectDir.path}$remotePath');
    await file.parent.create(recursive: true);
    await file.writeAsString(content);
  }

  Future<bool> isCached(String projectId, String remotePath) async {
    final projectDir = await getProjectCacheDir(projectId);
    final file = File('${projectDir.path}$remotePath');
    return await file.exists();
  }

  Future<void> clearProjectCache(String projectId) async {
    final projectDir = await getProjectCacheDir(projectId);
    if (await projectDir.exists()) {
      await projectDir.delete(recursive: true);
    }
  }
}
