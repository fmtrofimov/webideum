import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/chat_provider.dart';
import '../../providers/ui_provider.dart';
import 'chat_input.dart';

class ChatPanel extends ConsumerWidget {
  const ChatPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(chatProvider);
    final uiState = ref.watch(uiProvider);
    final screenWidth = MediaQuery.of(context).size.width;
    final resolved = uiState.resolveWidths(screenWidth);

    return Container(
      width: resolved.chatWidth,
      color: const Color(0xFF0F0B09),
      child: Stack(
        children: [
          // Main layout content
          Positioned.fill(
            child: Column(
              children: [
                Container(
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: const BoxDecoration(
                    color: Color(0xFF0A0705),
                    border: Border(
                      bottom: BorderSide(color: Color(0xFF1E140D), width: 1),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.auto_awesome_outlined, size: 14, color: Color(0xFFE67E22)),
                      const SizedBox(width: 10),
                      const Text(
                        'AI ASSISTANT',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.5,
                        ),
                      ),
                      const Spacer(),
                      if (state.messages.isNotEmpty)
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: () => ref.read(chatProvider.notifier).clearMessages(),
                            child: const Icon(Icons.delete_sweep_outlined, size: 16, color: Color(0xFF5A5A5A)),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: state.messages.isEmpty
                      ? _buildEmpty()
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                          itemCount: state.messages.length,
                          itemBuilder: (context, index) {
                            return _MessageBubble(message: state.messages[index]);
                          },
                        ),
                ),
                const Divider(height: 1, color: Color(0xFF1E140D)),
                const ChatInput(),
              ],
            ),
          ),
          // Drag handle for resizing panel width (left border of chat panel)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 8,
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeLeftRight,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragUpdate: (details) {
                  ref.read(uiProvider.notifier).updateChatWidth(details.delta.dx, screenWidth);
                },
                child: Container(
                  width: 8,
                  decoration: const BoxDecoration(
                    color: Colors.transparent,
                    border: Border(
                      left: BorderSide(color: Color(0xFF1E140D), width: 1.5),
                    ),
                  ),
                  child: Center(
                    child: Container(
                      width: 2.5,
                      height: 48,
                      decoration: BoxDecoration(
                        color: const Color(0xFF5A5A5A),
                        borderRadius: BorderRadius.circular(1.2),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF1A120B),
              border: Border.all(color: const Color(0xFF1E140D), width: 1),
            ),
            child: const Icon(Icons.auto_awesome, size: 32, color: Color(0xFFE67E22)),
          ),
          const SizedBox(height: 24),
          const Text(
            'INTELLIGENT PARTNER',
            style: TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Consult the AI about your architectural patterns',
            textAlign: TextAlign.center,
            style: TextStyle(color: const Color(0xFF5A5A5A), fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final dynamic message;

  const _MessageBubble({required this.message});

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == 'user';
    final isStreaming = message.isStreaming;

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: isUser ? const Color(0xFFE67E22) : const Color(0xFF1E140D),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Center(
                  child: Icon(
                    isUser ? Icons.person : Icons.auto_awesome,
                    size: 12,
                    color: isUser ? Colors.black : const Color(0xFFE67E22),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                isUser ? 'YOU' : 'WEBIDEUM AI',
                style: TextStyle(
                  color: isUser ? const Color(0xFFE67E22) : Colors.white,
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.0,
                ),
              ),
              const Spacer(),
              if (message.contextFiles != null && message.contextFiles.isNotEmpty)
                const Icon(Icons.attachment_rounded, size: 12, color: Color(0xFF5A5A5A)),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: isUser ? const Color(0xFF1A120B) : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              border: isUser ? Border.all(color: const Color(0xFF1E140D), width: 1) : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (message.contextFiles != null && message.contextFiles.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: message.contextFiles.map<Widget>((f) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E140D),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            f.fileName,
                            style: const TextStyle(
                              color: Color(0xFF969696),
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                Text(
                  message.content,
                  style: TextStyle(
                    color: isUser ? Colors.white : const Color(0xFFCCCCCC),
                    fontSize: 13,
                    height: 1.6,
                    fontWeight: isUser ? FontWeight.w300 : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
          if (isStreaming)
            const Padding(
              padding: EdgeInsets.only(top: 8, left: 4),
              child: SizedBox(
                width: 10, height: 10,
                child: CircularProgressIndicator(strokeWidth: 1.0, color: Color(0xFFE67E22)),
              ),
            ),
        ],
      ),
    );
  }
}
