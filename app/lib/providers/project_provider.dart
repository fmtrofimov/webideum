import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/file_node.dart';
import '../models/project_config.dart';
import '../services/cache_service.dart';
import '../services/file_system.dart';
import '../services/local_file_system.dart';
import '../services/ssh_file_system.dart';

enum ProjectMode { local, ssh, disconnected }

class ProjectState {
  final ProjectMode mode;
  final FileSystem? fs;
  final String? rootPath;
  final List<FileNode> files;
  final String currentPath;
  final Set<String> expandedPaths;
  final Map<String, List<FileNode>> dirCache;
  final String? error;
  final SshConnectionStatus sshStatus;
  final int pendingWritesCount;
  final bool isSyncing;
  final int syncProgress;
  final int syncTotal;
  final String? clipboardPath;
  final String? renamingPath;
  final TextEditingController? renameController;
  final String? hoveredPath;
  final String searchQuery;

  const ProjectState({
    this.mode = ProjectMode.disconnected,
    this.fs,
    this.rootPath,
    this.files = const [],
    this.currentPath = '',
    this.expandedPaths = const {},
    this.dirCache = const {},
    this.error,
    this.sshStatus = SshConnectionStatus.connected,
    this.pendingWritesCount = 0,
    this.isSyncing = false,
    this.syncProgress = 0,
    this.syncTotal = 0,
    this.clipboardPath,
    this.renamingPath,
    this.renameController,
    this.hoveredPath,
    this.searchQuery = '',
  });

  ProjectState copyWith({
    ProjectMode? mode,
    FileSystem? fs,
    String? rootPath,
    List<FileNode>? files,
    String? currentPath,
    Set<String>? expandedPaths,
    Map<String, List<FileNode>>? dirCache,
    String? error,
    SshConnectionStatus? sshStatus,
    int? pendingWritesCount,
    bool? isSyncing,
    int? syncProgress,
    int? syncTotal,
    String? clipboardPath,
    bool clearClipboard = false,
    String? renamingPath,
    bool clearRenaming = false,
    TextEditingController? renameController,
    String? hoveredPath,
    bool clearHovered = false,
    String? searchQuery,
  }) {
    return ProjectState(
      mode: mode ?? this.mode,
      fs: fs ?? this.fs,
      rootPath: rootPath ?? this.rootPath,
      files: files ?? this.files,
      currentPath: currentPath ?? this.currentPath,
      expandedPaths: expandedPaths ?? this.expandedPaths,
      dirCache: dirCache ?? this.dirCache,
      error: error,
      sshStatus: sshStatus ?? this.sshStatus,
      pendingWritesCount: pendingWritesCount ?? this.pendingWritesCount,
      isSyncing: isSyncing ?? this.isSyncing,
      syncProgress: syncProgress ?? this.syncProgress,
      syncTotal: syncTotal ?? this.syncTotal,
      clipboardPath: clearClipboard ? null : (clipboardPath ?? this.clipboardPath),
      renamingPath: clearRenaming ? null : (renamingPath ?? this.renamingPath),
      renameController: clearRenaming ? null : (renameController ?? this.renameController),
      hoveredPath: clearHovered ? null : (hoveredPath ?? this.hoveredPath),
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }

  List<FileNode> get flatNodes {
    if (searchQuery.isEmpty) {
      final result = <FileNode>[];
      _buildFlatNodes(files, result);
      return result;
    } else {
      final result = <FileNode>[];
      _buildFilteredNodes(files, result, searchQuery.toLowerCase());
      return result;
    }
  }

  void _buildFlatNodes(List<FileNode> nodes, List<FileNode> result) {
    for (final node in nodes) {
      result.add(node);
      if (node.isDirectory && expandedPaths.contains(node.path)) {
        final children = dirCache[node.path];
        if (children != null) {
          _buildFlatNodes(children, result);
        }
      }
    }
  }

  bool _buildFilteredNodes(List<FileNode> nodes, List<FileNode> result, String query) {
    bool hasAnyMatch = false;
    for (final node in nodes) {
      final nodeMatches = node.name.toLowerCase().contains(query);
      if (node.isDirectory) {
        final children = dirCache[node.path] ?? const [];
        final tempChildren = <FileNode>[];
        final childMatches = _buildFilteredNodes(children, tempChildren, query);
        if (nodeMatches || childMatches) {
          result.add(node);
          result.addAll(tempChildren);
          hasAnyMatch = true;
        }
      } else {
        if (nodeMatches) {
          result.add(node);
          hasAnyMatch = true;
        }
      }
    }
    return hasAnyMatch;
  }

  List<bool> getHasMore(String path) {
    // Basic implementation for now
    return List.filled(path.split('/').length - (rootPath?.split('/').length ?? 0), true);
  }

  bool isLastInParent(String path) => false;

  String get label {
    if (mode == ProjectMode.local) return rootPath ?? 'Local';
    if (mode == ProjectMode.ssh && fs is SshFileSystem) {
      return (fs! as SshFileSystem).label;
    }
    return 'Disconnected';
  }
}

class ProjectNotifier extends Notifier<ProjectState> {
  StreamSubscription<SshConnectionStatus>? _sshStatusSub;

  @override
  ProjectState build() => const ProjectState();

  Future<void> openLocalFolder(String path) async {
    _sshStatusSub?.cancel();
    _sshStatusSub = null;
    final localFs = LocalFileSystem(path: path);
    localFs.changeDirectory(path);

    state = state.copyWith(
      mode: ProjectMode.local,
      fs: localFs,
      rootPath: path,
      currentPath: path,
      expandedPaths: {path},
      dirCache: {},
      error: null,
    );

    await _cacheDir(path);
    await refreshFiles();
    _cacheLocalDirsRecursively(path);
  }

  Future<void> connectSsh(ProjectConfig config) async {
    _sshStatusSub?.cancel();
    final sshFs = SshFileSystem(path: config.remotePath);
    try {
      await sshFs.connect(config);
      state = state.copyWith(
        mode: ProjectMode.ssh,
        fs: sshFs,
        rootPath: config.remotePath,
        currentPath: config.remotePath,
        expandedPaths: {config.remotePath},
        dirCache: {},
        error: null,
        sshStatus: SshConnectionStatus.connected,
        pendingWritesCount: 0,
      );
      await _cacheDir(config.remotePath);
      await refreshFiles();

      _sshStatusSub = sshFs.statusStream.listen(_onSshStatusChanged);
      _cacheRemoteDirsRecursively(config.remotePath);
    } catch (e) {
      state = state.copyWith(error: e.toString());
    }
  }

  void _onSshStatusChanged(SshConnectionStatus status) {
    final fs = state.fs;
    final pending = (fs is SshFileSystem) ? fs.pendingWritesCount : 0;
    state = state.copyWith(
      sshStatus: status,
      pendingWritesCount: pending,
    );
  }

  Future<void> syncProject() async {
    final fs = state.fs;
    if (fs is! SshFileSystem) return;

    final cache = CacheService.instance;
    final projectId = fs.projectId;
    final rootPath = state.rootPath ?? '/';

    try {
      state = state.copyWith(isSyncing: true, syncProgress: 0, syncTotal: 0);

      final allFiles = <FileNode>[];
      await _collectRemoteFiles(fs, rootPath, allFiles);

      final filesOnly = allFiles.where((f) => !f.isDirectory).toList();
      state = state.copyWith(syncTotal: filesOnly.length, syncProgress: 0);

      for (var i = 0; i < filesOnly.length; i++) {
        final file = filesOnly[i];
        try {
          final content = await fs.readFile(file.path);
          await cache.cacheFile(projectId, file.path, content);
        } catch (_) {}
        state = state.copyWith(syncProgress: i + 1);
      }

      state = state.copyWith(isSyncing: false);
    } catch (e) {
      state = state.copyWith(isSyncing: false, error: e.toString());
    }
  }

  Future<void> _collectRemoteFiles(
    SshFileSystem fs,
    String path,
    List<FileNode> out,
  ) async {
    final ignoredDirs = {
      'build',
      'target',
      'node_modules',
      '.git',
      '.dart_tool',
      '.idea',
      '.gradle',
      'ios',
      'android',
      'macos',
      'windows',
      'linux',
    };
    try {
      final entries = await fs.listDir(path);
      for (final entry in entries) {
        out.add(entry);
        if (entry.isDirectory) {
          final name = entry.path.split('/').last;
          if (!ignoredDirs.contains(name.toLowerCase())) {
            await _collectRemoteFiles(fs, entry.path, out);
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _cacheDir(String path) async {
    final fs = state.fs;
    if (fs == null) return;
    try {
      final entries = await fs.listDir(path);
      final newCache = Map<String, List<FileNode>>.from(state.dirCache);
      newCache[path] = entries;
      state = state.copyWith(dirCache: newCache);
    } catch (_) {}
  }

  Future<void> toggleDir(String path) async {
    final expanded = Set<String>.from(state.expandedPaths);
    if (expanded.contains(path)) {
      expanded.remove(path);
      state = state.copyWith(expandedPaths: expanded);
    } else {
      expanded.add(path);
      state = state.copyWith(expandedPaths: expanded);
      if (!state.dirCache.containsKey(path)) {
        await _cacheDir(path);
      }
    }
  }

  Future<void> refreshFiles() async {
    final fs = state.fs;
    if (fs == null) return;
    try {
      final files = await fs.listDir(state.currentPath);
      final newCache = Map<String, List<FileNode>>.from(state.dirCache);
      newCache[state.currentPath] = files;
      state = state.copyWith(files: files, dirCache: newCache, error: null);
    } catch (e) {
      state = state.copyWith(error: e.toString());
    }
  }

  Future<void> changeDirectory(String path) async {
    final fs = state.fs;
    if (fs is LocalFileSystem) {
      fs.changeDirectory(path);
    } else if (fs is SshFileSystem) {
      fs.changeDirectory(path);
    }
    state = state.copyWith(currentPath: path);
    if (!state.dirCache.containsKey(path)) {
      await _cacheDir(path);
    }
    await refreshFiles();
  }

  Future<String> readFile(String path) async {
    final fs = state.fs;
    if (fs == null) throw Exception('No filesystem');
    try {
      return await fs.readFile(path);
    } catch (_) {
      final cache = CacheService.instance;
      final sshFs = state.fs;
      final projectId = (sshFs is SshFileSystem) ? sshFs.projectId : '';
      return cache.getCachedContent(projectId, path);
    }
  }

  Future<bool> writeFile(String path, String content) async {
    final fs = state.fs;
    if (fs == null) return false;
    try {
      final ok = await fs.writeFile(path, content);
      if (!ok) {
        state = state.copyWith(error: 'Failed to write file');
      }
      return ok;
    } catch (e) {
      state = state.copyWith(error: e.toString());
      return false;
    }
  }

  Future<bool> createFile(String path) async {
    final fs = state.fs;
    if (fs == null) return false;
    final ok = await fs.createFile(path);
    if (ok) await _refreshParentDir(path);
    return ok;
  }

  Future<bool> createDirectory(String path) async {
    final fs = state.fs;
    if (fs == null) return false;
    final ok = await fs.createDirectory(path);
    if (ok) await _refreshParentDir(path);
    return ok;
  }

  Future<bool> renameNode(String oldPath, String newPath) async {
    final fs = state.fs;
    if (fs == null) return false;
    final ok = await fs.rename(oldPath, newPath);
    if (ok) {
      await _refreshParentDir(oldPath);
      await _refreshParentDir(newPath);
    }
    return ok;
  }

  Future<bool> deleteNode(String path) async {
    final fs = state.fs;
    if (fs == null) return false;
    final ok = await fs.delete(path);
    if (ok) await _refreshParentDir(path);
    return ok;
  }

  Future<bool> copyNode(String sourcePath, String destPath) async {
    final fs = state.fs;
    if (fs == null) return false;
    final ok = await fs.copy(sourcePath, destPath);
    if (ok) await _refreshParentDir(destPath);
    return ok;
  }

  void setClipboard(String? path) {
    state = state.copyWith(clipboardPath: path);
  }

  void setHoveredPath(String? path) {
    state = state.copyWith(hoveredPath: path, clearHovered: path == null);
  }

  void startRename(String path, String currentName) {
    final controller = TextEditingController(text: currentName);
    state = state.copyWith(
      renamingPath: path,
      renameController: controller,
    );
  }

  void cancelRename() {
    state.renameController?.dispose();
    state = state.copyWith(clearRenaming: true);
  }

  Future<void> confirmRename() async {
    final path = state.renamingPath;
    final newName = state.renameController?.text.trim();
    if (path == null || newName == null || newName.isEmpty) {
      cancelRename();
      return;
    }

    final parent = path.substring(0, path.lastIndexOf('/'));
    final newPath = parent.isEmpty ? newName : '$parent/$newName';

    if (path == newPath) {
      cancelRename();
      return;
    }

    final ok = await renameNode(path, newPath);
    if (ok) {
      cancelRename();
      await refreshFiles();
    }
  }

  Future<bool> pasteFromClipboard(String destDir) async {
    final src = state.clipboardPath;
    if (src == null) return false;
    final name = src.split('/').last;
    final dest = '${destDir}${destDir.endsWith('/') ? '' : '/'}$name';
    final ok = await copyNode(src, dest);
    if (ok) setClipboard(null);
    return ok;
  }

  Future<void> _refreshParentDir(String path) async {
    final lastSlash = path.lastIndexOf('/');
    final parent = lastSlash == -1 ? '' : path.substring(0, lastSlash);
    
    // If parent is empty, it means the file was in the root of the project
    // Use rootPath as the effective parent for refreshing
    final effectiveParent = parent.isEmpty ? (state.rootPath ?? '') : parent;
    
    if (effectiveParent.isEmpty) return;

    if (state.expandedPaths.contains(effectiveParent) || effectiveParent == state.currentPath) {
      final fs = state.fs;
      if (fs == null) return;
      try {
        final entries = await fs.listDir(effectiveParent);
        final newCache = Map<String, List<FileNode>>.from(state.dirCache);
        newCache[effectiveParent] = entries;
        
        if (effectiveParent == state.currentPath) {
          state = state.copyWith(files: entries, dirCache: newCache);
        } else {
          state = state.copyWith(dirCache: newCache);
        }
      } catch (_) {}
    }
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  Future<void> _cacheLocalDirsRecursively(String path) async {
    final fs = state.fs;
    if (fs == null) return;
    final localCache = <String, List<FileNode>>{};
    
    final ignoredDirs = {
      'build',
      'target',
      'node_modules',
      '.git',
      '.dart_tool',
      '.idea',
      '.gradle',
      'ios',
      'android',
      'macos',
      'windows',
      'linux',
    };
    
    Future<void> collect(String current) async {
      try {
        final entries = await fs.listDir(current);
        localCache[current] = entries;
        for (final entry in entries) {
          if (entry.isDirectory) {
            final name = entry.path.split('/').last;
            if (!ignoredDirs.contains(name.toLowerCase())) {
              await collect(entry.path);
            }
          }
        }
      } catch (_) {}
    }
    
    await collect(path);
    
    if (state.fs == fs) {
      final newCache = Map<String, List<FileNode>>.from(state.dirCache);
      newCache.addAll(localCache);
      state = state.copyWith(dirCache: newCache);
    }
  }

  Future<void> _cacheRemoteDirsRecursively(String path) async {
    final fs = state.fs;
    if (fs is! SshFileSystem) return;
    final localCache = <String, List<FileNode>>{};
    
    final ignoredDirs = {
      'build',
      'target',
      'node_modules',
      '.git',
      '.dart_tool',
      '.idea',
      '.gradle',
      'ios',
      'android',
      'macos',
      'windows',
      'linux',
    };
    
    Future<void> collect(String current) async {
      try {
        final entries = await fs.listDir(current);
        localCache[current] = entries;
        for (final entry in entries) {
          if (entry.isDirectory) {
            final name = entry.path.split('/').last;
            if (!ignoredDirs.contains(name.toLowerCase())) {
              await collect(entry.path);
            }
          }
        }
      } catch (_) {}
    }
    
    await collect(path);
    
    if (state.fs == fs) {
      final newCache = Map<String, List<FileNode>>.from(state.dirCache);
      newCache.addAll(localCache);
      state = state.copyWith(dirCache: newCache);
    }
  }

  Future<void> disconnect() async {
    _sshStatusSub?.cancel();
    _sshStatusSub = null;
    await state.fs?.disconnect();
    state = const ProjectState();
  }

}

final projectProvider = NotifierProvider<ProjectNotifier, ProjectState>(
  ProjectNotifier.new,
);
