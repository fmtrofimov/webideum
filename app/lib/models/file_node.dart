class FileNode {
  final String name;
  final String path;
  final bool isDirectory;
  final int size;
  final int mtime;

  const FileNode({
    required this.name,
    required this.path,
    required this.isDirectory,
    this.size = 0,
    this.mtime = 0,
  });

  factory FileNode.fromJson(Map<String, dynamic> json) {
    return FileNode(
      name: json['name'] as String,
      path: json['path'] as String,
      isDirectory: json['file_type'] == 'directory',
      size: json['size'] as int? ?? 0,
      mtime: json['mtime'] as int? ?? 0,
    );
  }
}
