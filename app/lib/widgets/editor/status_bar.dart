import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/editor_provider.dart';
import '../../providers/project_provider.dart';
import '../../services/ssh_file_system.dart';

class StatusBar extends ConsumerWidget {
  final VoidCallback? onToggleChat;
  final bool isChatVisible;
  final VoidCallback? onToggleBrowser;
  final bool isBrowserVisible;

  const StatusBar({
    super.key,
    this.onToggleChat,
    this.isChatVisible = false,
    this.onToggleBrowser,
    this.isBrowserVisible = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final editorState = ref.watch(editorProvider);
    final projectState = ref.watch(projectProvider);
    final isLocal = projectState.mode == ProjectMode.local;
    final isSsh = projectState.mode == ProjectMode.ssh;

    Color statusColor;
    IconData statusIcon;
    String statusLabel;
    if (isSsh) {
      switch (projectState.sshStatus) {
        case SshConnectionStatus.connected:
          statusColor = const Color(0xFF005A9E);
          statusIcon = Icons.terminal;
          statusLabel = 'SSH: Connected';
          break;
        case SshConnectionStatus.reconnecting:
          statusColor = const Color(0xFFD4A017);
          statusIcon = Icons.sync;
          statusLabel = 'SSH: Reconnecting...';
          break;
        case SshConnectionStatus.offline:
          statusColor = const Color(0xFF8B0000);
          statusIcon = Icons.cloud_off;
          statusLabel = 'SSH: Offline';
          break;
      }
    } else {
      statusColor = const Color(0xFF005A9E);
      statusIcon = Icons.terminal;
      statusLabel = 'SSH: Connected';
    }

    return Container(
      height: 28,
      decoration: const BoxDecoration(
        color: Color(0xFF0A0705),
        border: Border(
          top: BorderSide(color: Color(0xFF1E140D), width: 1),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          if (isSsh)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: statusColor.withValues(alpha: 0.3), width: 1),
              ),
              child: Row(
                children: [
                  Icon(statusIcon, size: 12, color: statusColor.withValues(alpha: 1.0)),
                  const SizedBox(width: 8),
                  Text(
                    statusLabel.toUpperCase(),
                    style: TextStyle(
                      color: statusColor.withValues(alpha: 1.0),
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.0,
                    ),
                  ),
                  if (projectState.pendingWritesCount > 0) ...[
                    const SizedBox(width: 8),
                    Container(
                      width: 3, height: 3,
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFE67E22)),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${projectState.pendingWritesCount}',
                      style: const TextStyle(
                        color: Color(0xFFE67E22),
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          if (isLocal)
            Row(
              children: [
                const Icon(Icons.auto_awesome_mosaic_outlined, size: 14, color: Color(0xFFE67E22)),
                const SizedBox(width: 8),
                Text(
                  'LOCAL PROJECT',
                  style: TextStyle(
                    color: const Color(0xFFE67E22).withValues(alpha: 0.9), 
                    fontSize: 9, 
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.0,
                  ),
                ),
              ],
            ),
          if (projectState.isSyncing)
            Row(
              children: [
                const SizedBox(width: 16),
                const SizedBox(
                  width: 8, height: 8,
                  child: CircularProgressIndicator(strokeWidth: 1.0, color: Color(0xFFE67E22)),
                ),
                const SizedBox(width: 8),
                Text(
                  'SYNCING',
                  style: TextStyle(color: const Color(0xFFE67E22), fontSize: 9, fontWeight: FontWeight.bold, letterSpacing: 1.0),
                ),
              ],
            ),
          const Spacer(),
          const Text(
            'UTF-8',
            style: TextStyle(color: Color(0xFF5A5A5A), fontSize: 9, fontWeight: FontWeight.bold, letterSpacing: 1.0),
          ),
          const SizedBox(width: 24),
          Text(
            'LN ${editorState.cursorLine}, COL ${editorState.cursorColumn}',
            style: const TextStyle(color: Color(0xFF969696), fontSize: 9, fontWeight: FontWeight.bold, letterSpacing: 1.0),
          ),
          const SizedBox(width: 20),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: onToggleChat,
              child: Icon(
                isChatVisible ? Icons.smart_toy : Icons.smart_toy_outlined,
                size: 14,
                color: isChatVisible
                    ? const Color(0xFFE67E22)
                    : const Color(0xFF5A5A5A),
              ),
            ),
          ),
          const SizedBox(width: 12),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: onToggleBrowser,
              child: Icon(
                isBrowserVisible ? Icons.language : Icons.language_outlined,
                size: 14,
                color: isBrowserVisible
                    ? const Color(0xFFE67E22)
                    : const Color(0xFF5A5A5A),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Icon(
            isSsh && projectState.sshStatus == SshConnectionStatus.connected
                ? Icons.verified_user_outlined
                : isSsh && projectState.sshStatus == SshConnectionStatus.offline
                    ? Icons.gpp_bad_outlined
                    : Icons.verified_user_outlined,
            size: 14,
            color: isSsh && projectState.sshStatus == SshConnectionStatus.offline
                ? const Color(0xFFF44336)
                : const Color(0xFFE67E22),
          ),
        ],
      ),
    );
  }
}
