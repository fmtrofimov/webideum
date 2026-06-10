import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/chat_message.dart';
import '../services/ai_service.dart';

class ChatState {
  final List<ChatMessage> messages;
  final List<ContextFile> pendingContext;
  final String currentInput;
  final bool isLoading;
  final String? error;

  const ChatState({
    this.messages = const [],
    this.pendingContext = const [],
    this.currentInput = '',
    this.isLoading = false,
    this.error,
  });

  ChatState copyWith({
    List<ChatMessage>? messages,
    List<ContextFile>? pendingContext,
    String? currentInput,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) {
    return ChatState(
      messages: messages ?? this.messages,
      pendingContext: pendingContext ?? this.pendingContext,
      currentInput: currentInput ?? this.currentInput,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : error ?? this.error,
    );
  }
}

class ChatNotifier extends Notifier<ChatState> {
  int _msgCounter = 0;
  StreamSubscription<String>? _streamSub;

  @override
  ChatState build() {
    AiService.instance.loadConfig();
    return const ChatState();
  }

  void setInput(String value) {
    state = state.copyWith(currentInput: value);
  }

  void addContextFile(ContextFile file) {
    final alreadyExists = state.pendingContext.any((c) => 
      c.path == file.path && c.startLine == file.startLine && c.endLine == file.endLine
    );
    if (alreadyExists) return;
    state = state.copyWith(
      pendingContext: [...state.pendingContext, file],
    );
  }

  void removeContextFile(ContextFile file) {
    state = state.copyWith(
      pendingContext: state.pendingContext.where((c) => 
        !(c.path == file.path && c.startLine == file.startLine && c.endLine == file.endLine)
      ).toList(),
    );
  }

  void clearContext() {
    state = state.copyWith(pendingContext: []);
  }

  Future<void> sendMessage(String text) async {
    if (text.trim().isEmpty) return;

    final contextFiles = List<ContextFile>.from(state.pendingContext);
    final userMsg = ChatMessage(
      id: _nextId(),
      role: 'user',
      content: text,
      contextFiles: contextFiles,
      timestamp: DateTime.now(),
    );

    state = state.copyWith(
      messages: [...state.messages, userMsg],
      currentInput: '',
      pendingContext: [],
      isLoading: true,
    );

    final assistantId = _nextId();
    final assistantMsg = ChatMessage(
      id: assistantId,
      role: 'assistant',
      content: '',
      timestamp: DateTime.now(),
      isStreaming: true,
    );

    state = state.copyWith(
      messages: [...state.messages, assistantMsg],
    );

    try {
      final contextBlocks = contextFiles.map((f) => f.toPromptBlock()).toList();

      _streamSub = AiService.instance.executeStreaming(
        prompt: text,
        contextBlocks: contextBlocks,
      ).listen(
        (chunk) {
          final msgs = state.messages;
          final index = msgs.indexWhere((m) => m.id == assistantId);
          if (index < 0) return;
          final updated = msgs[index].copyWith(
            content: msgs[index].content + chunk,
          );
          final newMsgs = [...msgs];
          newMsgs[index] = updated;
          state = state.copyWith(messages: newMsgs);
        },
        onDone: () {
          final msgs = state.messages;
          final index = msgs.indexWhere((m) => m.id == assistantId);
          if (index < 0) return;
          final updated = msgs[index].copyWith(isStreaming: false);
          final newMsgs = [...msgs];
          newMsgs[index] = updated;
          state = state.copyWith(messages: newMsgs, isLoading: false);
        },
        onError: (e) {
          final msgs = state.messages;
          final index = msgs.indexWhere((m) => m.id == assistantId);
          if (index < 0) return;
          final updated = msgs[index].copyWith(
            content: 'Error: $e',
            isStreaming: false,
          );
          final newMsgs = [...msgs];
          newMsgs[index] = updated;
          state = state.copyWith(messages: newMsgs, isLoading: false, error: '$e');
        },
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: '$e');
    }
  }

  void addCodeSelectionAsContext(String filePath, String content, int startLine, int endLine) {
    final label = filePath.split('/').last;
    addContextFile(ContextFile(
      path: filePath,
      content: content,
      startLine: startLine,
      endLine: endLine,
      label: label,
    ));
  }

  void clearMessages() {
    _streamSub?.cancel();
    state = const ChatState();
  }

  String _nextId() {
    _msgCounter++;
    return 'msg_${DateTime.now().millisecondsSinceEpoch}_$_msgCounter';
  }

}

final chatProvider = NotifierProvider<ChatNotifier, ChatState>(
  ChatNotifier.new,
);
