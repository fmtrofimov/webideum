class BufferedWrite {
  final String path;
  final String content;
  final DateTime timestamp;

  const BufferedWrite({
    required this.path,
    required this.content,
    required this.timestamp,
  });
}
