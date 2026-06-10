class ContextFile {
  final String path;
  final String content;
  final int startLine;
  final int endLine;
  final String label;

  const ContextFile({
    required this.path,
    required this.content,
    this.startLine = 0,
    this.endLine = 0,
    this.label = '',
  });

  String get fileName => path.split('/').last;

  String get description {
    if (startLine > 0 || endLine > 0) {
      return '$fileName ($startLine:$endLine)';
    }
    return fileName;
  }

  String toPromptBlock() {
    final buf = StringBuffer();
    buf.writeln('File: $path');
    if (startLine > 0 || endLine > 0) {
      buf.writeln('Lines: $startLine-$endLine');
    }
    buf.writeln('```');
    buf.writeln(content);
    buf.writeln('```');
    return buf.toString();
  }
}

class ChatMessage {
  final String id;
  final String role;
  final String content;
  final List<ContextFile> contextFiles;
  final DateTime timestamp;
  final bool isStreaming;

  const ChatMessage({
    required this.id,
    required this.role,
    this.content = '',
    this.contextFiles = const [],
    required this.timestamp,
    this.isStreaming = false,
  });

  ChatMessage copyWith({
    String? id,
    String? role,
    String? content,
    List<ContextFile>? contextFiles,
    DateTime? timestamp,
    bool? isStreaming,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      role: role ?? this.role,
      content: content ?? this.content,
      contextFiles: contextFiles ?? this.contextFiles,
      timestamp: timestamp ?? this.timestamp,
      isStreaming: isStreaming ?? this.isStreaming,
    );
  }
}
