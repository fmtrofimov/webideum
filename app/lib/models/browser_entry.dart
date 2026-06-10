class ConsoleLog {
  final String id;
  final String level;
  final String message;
  final DateTime timestamp;

  const ConsoleLog({
    required this.id,
    required this.level,
    required this.message,
    required this.timestamp,
  });

  String get formatted => '[$level] $message';
}

class NetworkRequest {
  final String id;
  final String method;
  final String url;
  final int? statusCode;
  final int? durationMs;
  final DateTime timestamp;

  const NetworkRequest({
    required this.id,
    required this.method,
    required this.url,
    this.statusCode,
    this.durationMs,
    required this.timestamp,
  });

  String get formatted {
    final status = statusCode != null ? '${statusCode!}' : '...';
    return '$status $method $url';
  }
}

enum InspectorTab { logs, network, elements }
