import 'dart:async';
import 'dart:convert';
import 'dart:io';

class AiConfig {
  final String cli;
  final List<String> args;
  final String model;

  const AiConfig({
    this.cli = 'opencode',
    this.args = const [],
    this.model = 'default',
  });

  factory AiConfig.fromJson(Map<String, dynamic> json) {
    return AiConfig(
      cli: json['cli'] as String? ?? 'opencode',
      args: (json['args'] as List?)?.cast<String>() ?? [],
      model: json['model'] as String? ?? 'default',
    );
  }
}

class AiService {
  static AiService? _instance;
  static AiService get instance => _instance ??= AiService._();

  AiService._();

  AiConfig _config = const AiConfig();

  AiConfig get config => _config;

  Future<void> loadConfig() async {
    try {
      final home = Platform.environment['HOME'] ?? '/tmp';
      final configFile = File('$home/.webideum/config.json');
      if (await configFile.exists()) {
        final json = jsonDecode(await configFile.readAsString());
        final aiJson = json['ai'] as Map<String, dynamic>?;
        if (aiJson != null) {
          _config = AiConfig.fromJson(aiJson);
        }
      }
    } catch (_) {}
  }

  Future<String> execute({
    required String prompt,
    List<String> contextBlocks = const [],
  }) async {
    final fullPrompt = StringBuffer();
    if (contextBlocks.isNotEmpty) {
      fullPrompt.writeln('## Context');
      for (final block in contextBlocks) {
        fullPrompt.writeln(block);
        fullPrompt.writeln();
      }
    }
    fullPrompt.writeln('## Prompt');
    fullPrompt.writeln(prompt);

    try {
      final process = await Process.start(
        _config.cli,
        _config.args,
        runInShell: true,
      );

      process.stdin.writeln(fullPrompt.toString());
      await process.stdin.flush();
      process.stdin.close();

      final output = await process.stdout.transform(utf8.decoder).join();
      await process.stderr.drain();
      return output.trim();
    } catch (e) {
      throw Exception('AI execution failed: $e');
    }
  }

  Stream<String> executeStreaming({
    required String prompt,
    List<String> contextBlocks = const [],
  }) async* {
    final fullPrompt = StringBuffer();
    if (contextBlocks.isNotEmpty) {
      fullPrompt.writeln('## Context');
      for (final block in contextBlocks) {
        fullPrompt.writeln(block);
        fullPrompt.writeln();
      }
    }
    fullPrompt.writeln('## Prompt');
    fullPrompt.writeln(prompt);

    try {
      final process = await Process.start(
        _config.cli,
        _config.args,
        runInShell: true,
      );

      process.stdin.writeln(fullPrompt.toString());
      await process.stdin.flush();
      process.stdin.close();

      await for (final chunk in process.stdout.transform(utf8.decoder)) {
        yield chunk;
      }
    } catch (e) {
      yield 'Error: $e';
    }
  }
}
