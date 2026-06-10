class EditorTab {
  final String id;
  final String filePath;
  final String fileName;
  final String content;
  final bool isDirty;

  const EditorTab({
    required this.id,
    required this.filePath,
    required this.fileName,
    this.content = '',
    this.isDirty = false,
  });

  EditorTab copyWith({
    String? id,
    String? filePath,
    String? fileName,
    String? content,
    bool? isDirty,
  }) {
    return EditorTab(
      id: id ?? this.id,
      filePath: filePath ?? this.filePath,
      fileName: fileName ?? this.fileName,
      content: content ?? this.content,
      isDirty: isDirty ?? this.isDirty,
    );
  }
}
