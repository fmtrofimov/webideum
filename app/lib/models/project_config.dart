class ProjectConfig {
  final String host;
  final int port;
  final String user;
  final int authType;
  final String? credentials;
  final String remotePath;
  final bool syncLocally;

  const ProjectConfig({
    required this.host,
    this.port = 22,
    required this.user,
    this.authType = 2,
    this.credentials,
    this.remotePath = '/',
    this.syncLocally = true,
  });

  Map<String, dynamic> toJson() => {
    'host': host,
    'port': port,
    'user': user,
    'authType': authType,
    'credentials': credentials,
    'remotePath': remotePath,
    'syncLocally': syncLocally,
  };

  factory ProjectConfig.fromJson(Map<String, dynamic> json) => ProjectConfig(
    host: json['host'] as String,
    port: json['port'] as int? ?? 22,
    user: json['user'] as String,
    authType: json['authType'] as int? ?? 2,
    credentials: json['credentials'] as String?,
    remotePath: json['remotePath'] as String? ?? '/',
    syncLocally: json['syncLocally'] as bool? ?? true,
  );
}
