import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/project_provider.dart';

class SyncDialog extends ConsumerStatefulWidget {
  const SyncDialog({super.key});

  @override
  ConsumerState<SyncDialog> createState() => _SyncDialogState();
}

class _SyncDialogState extends ConsumerState<SyncDialog> {
  @override
  Widget build(BuildContext context) {
    final state = ref.watch(projectProvider);

    return AlertDialog(
      backgroundColor: const Color(0xFF252526),
      title: const Text(
        'Sync Project',
        style: TextStyle(color: Colors.white),
      ),
      content: state.isSyncing
          ? _buildProgress(state)
          : const Text(
              'Do you want to sync the remote project to local cache?\n'
              'This will download all files for offline access.',
              style: TextStyle(color: Color(0xFFCCCCCC)),
            ),
      actions: state.isSyncing
          ? []
          : [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('No'),
              ),
              FilledButton(
                onPressed: () async {
                  ref.read(projectProvider.notifier).syncProject();
                },
                child: const Text('Sync'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Skip'),
              ),
            ],
    );
  }

  Widget _buildProgress(ProjectState state) {
    final total = state.syncTotal;
    final progress = state.syncProgress;
    final pct = total > 0 ? progress / total : 0.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Downloading files...',
          style: TextStyle(color: Color(0xFFCCCCCC)),
        ),
        const SizedBox(height: 12),
        LinearProgressIndicator(value: pct),
        const SizedBox(height: 8),
        Text(
          '$progress / $total files',
          style: const TextStyle(color: Color(0xFF969696), fontSize: 12),
        ),
      ],
    );
  }
}

Future<bool?> showSyncDialog(BuildContext context, WidgetRef ref) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const SyncDialog(),
  );
}
