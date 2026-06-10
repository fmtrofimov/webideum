import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/browser_entry.dart';
import '../../models/chat_message.dart';
import '../../providers/browser_provider.dart';
import '../../providers/chat_provider.dart';
import '../../providers/ui_provider.dart';

class InspectorPanel extends ConsumerWidget {
  final void Function(dynamic entry)? onDragToChat;

  const InspectorPanel({super.key, this.onDragToChat});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(browserProvider);

    Widget content;
    if (state.activeInspectorTab == InspectorTab.logs) {
      content = _buildLogList(state.logs);
    } else if (state.activeInspectorTab == InspectorTab.network) {
      content = _buildNetworkList(state.networkRequests);
    } else {
      content = _buildElementsView(state, ref, context);
    }

    return Container(
      color: const Color(0xFF0F0B09),
      child: Column(
        children: [
          _buildTabBar(state, ref),
          const Divider(height: 1, color: Color(0xFF1E140D)),
          Expanded(child: content),
        ],
      ),
    );
  }

  Widget _buildTabBar(BrowserState state, WidgetRef ref) {
    return Row(
      children: [
        _tab('Console (${state.logs.length})', state.activeInspectorTab == InspectorTab.logs,
            () => ref.read(browserProvider.notifier).setInspectorTab(InspectorTab.logs)),
        _tab('Network (${state.networkRequests.length})', state.activeInspectorTab == InspectorTab.network,
            () => ref.read(browserProvider.notifier).setInspectorTab(InspectorTab.network)),
        _tab('Elements', state.activeInspectorTab == InspectorTab.elements,
            () => ref.read(browserProvider.notifier).setInspectorTab(InspectorTab.elements)),
        const Spacer(),
        GestureDetector(
          onTap: () => ref.read(browserProvider.notifier).clearLogs(),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Icon(Icons.delete_outline_rounded, size: 13, color: Color(0xFF5A5A5A)),
          ),
        ),
      ],
    );
  }

  Widget _tab(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: active ? const Color(0xFFE67E22) : Colors.transparent,
              width: 1.5,
            ),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? const Color(0xFFCCCCCC) : const Color(0xFF5A5A5A),
            fontSize: 10,
            fontWeight: active ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  Widget _buildLogList(List<ConsoleLog> logs) {
    if (logs.isEmpty) {
      return const Center(
        child: Text('No console output', style: TextStyle(color: Color(0xFF5A5A5A), fontSize: 11)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: logs.length,
      itemBuilder: (context, index) {
        final log = logs[index];
        return _LogItem(log: log, onDragToChat: onDragToChat);
      },
    );
  }

  Widget _buildNetworkList(List<NetworkRequest> requests) {
    if (requests.isEmpty) {
      return const Center(
        child: Text('No network requests', style: TextStyle(color: Color(0xFF5A5A5A), fontSize: 11)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: requests.length,
      itemBuilder: (context, index) {
        final req = requests[index];
        return _NetworkItem(request: req, onDragToChat: onDragToChat);
      },
    );
  }

  Widget _buildElementsView(BrowserState state, WidgetRef ref, BuildContext context) {
    if (state.selectedHtml.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                state.isInspectMode ? Icons.ads_click_rounded : Icons.mouse_rounded,
                size: 24,
                color: state.isInspectMode ? const Color(0xFFE67E22) : const Color(0xFF454545),
              ),
              const SizedBox(height: 8),
              Text(
                state.isInspectMode
                    ? 'Click on any element in the page to select it...'
                    : 'Click the "Inspect" icon in the toolbar, then select an element.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFF5A5A5A), fontSize: 11),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(8.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text(
                'Outer HTML',
                style: TextStyle(color: Color(0xFF888888), fontSize: 10, fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              ElevatedButton.icon(
                onPressed: () {
                  final contextFile = ref.read(browserProvider.notifier).selectedHtmlToContextFile();
                  ref.read(chatProvider.notifier).addContextFile(contextFile);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('HTML Element referenced to Agent!'),
                      duration: Duration(seconds: 2),
                    ),
                  );
                },
                icon: const Icon(Icons.send_rounded, size: 10, color: Colors.white),
                label: const Text('REFER TO AGENT', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.white)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFE67E22),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF0A0705),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFF1E140D), width: 1),
              ),
              child: SingleChildScrollView(
                child: SelectionArea(
                  child: Text(
                    state.selectedHtml,
                    style: const TextStyle(
                      color: Color(0xFFD4B196),
                      fontSize: 10,
                      fontFamily: 'JetBrains Mono',
                      fontFamilyFallback: ['monospace'],
                      height: 1.4,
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
}

class _LogItem extends StatefulWidget {
  final ConsoleLog log;
  final void Function(dynamic entry)? onDragToChat;

  const _LogItem({required this.log, this.onDragToChat});

  @override
  State<_LogItem> createState() => _LogItemState();
}

class _LogItemState extends State<_LogItem> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final color = widget.log.level == 'error'
        ? const Color(0xFFCC6666)
        : widget.log.level == 'warn'
            ? const Color(0xFFD4A017)
            : const Color(0xFF8A8A8A);

    final contextFile = ContextFile(
      path: 'browser:console:${widget.log.id}',
      content: widget.log.formatted,
      label: 'console.log',
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          onTap: () => setState(() => _expanded = !_expanded),
          onSecondaryTap: () {
            widget.onDragToChat?.call(widget.log);
          },
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              color: _expanded ? const Color(0xFF1E140D).withValues(alpha: 0.3) : Colors.transparent,
              child: Row(
                children: [
                  Container(
                    width: 4, height: 12,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                  Text(
                    '[${widget.log.level.toUpperCase()}]',
                    style: TextStyle(color: color.withValues(alpha: 0.7), fontSize: 9, fontFamily: 'JetBrains Mono', fontFamilyFallback: const ['monospace']),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      widget.log.message,
                      style: TextStyle(
                        color: widget.log.level == 'error' ? const Color(0xFFCC6666) : const Color(0xFFCCCCCC),
                        fontSize: 10,
                        fontFamily: 'JetBrains Mono',
                        fontFamilyFallback: const ['monospace'],
                      ),
                      maxLines: _expanded ? 100 : 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    _expanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                    size: 12,
                    color: const Color(0xFF5A5A5A),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_expanded)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
            color: const Color(0xFF0A0705),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Log Details',
                  style: TextStyle(color: Color(0xFF8A8A8A), fontSize: 9, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  widget.log.message,
                  style: const TextStyle(
                    color: Color(0xFFCCCCCC),
                    fontSize: 10,
                    fontFamily: 'JetBrains Mono',
                    fontFamilyFallback: ['monospace'],
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Consumer(
                      builder: (context, ref, child) {
                        return ElevatedButton.icon(
                          onPressed: () {
                            ref.read(chatProvider.notifier).addContextFile(contextFile);
                            ref.read(uiProvider.notifier).setChatVisible(true);
                          },
                          icon: const Icon(Icons.auto_awesome, size: 12, color: Colors.black),
                          label: const Text(
                            'REFER TO AI',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.0,
                              color: Colors.black,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFE67E22),
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            minimumSize: const Size(110, 28),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                            elevation: 1,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        const Divider(height: 1, color: Color(0xFF1E140D)),
      ],
    );
  }
}

class _NetworkItem extends StatefulWidget {
  final NetworkRequest request;
  final void Function(dynamic entry)? onDragToChat;

  const _NetworkItem({required this.request, this.onDragToChat});

  @override
  State<_NetworkItem> createState() => _NetworkItemState();
}

class _NetworkItemState extends State<_NetworkItem> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final statusColor = widget.request.statusCode == null
        ? const Color(0xFF5A5A5A)
        : widget.request.statusCode! < 300
            ? const Color(0xFF4EC9B0)
            : widget.request.statusCode! < 400
                ? const Color(0xFFD4A017)
                : const Color(0xFFCC6666);

    final contextFile = ContextFile(
      path: 'browser:network:${widget.request.id}',
      content: '''[Network Request]
ID: ${widget.request.id}
Method: ${widget.request.method}
URL: ${widget.request.url}
Status: ${widget.request.statusCode ?? 'Pending'}
Duration: ${widget.request.durationMs != null ? '${widget.request.durationMs}ms' : 'Pending'}
Time: ${widget.request.timestamp}''',
      label: '${widget.request.method} request',
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          onTap: () => setState(() => _expanded = !_expanded),
          onSecondaryTap: () {
            widget.onDragToChat?.call(widget.request);
          },
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              color: _expanded ? const Color(0xFF1E140D).withValues(alpha: 0.3) : Colors.transparent,
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(2),
                      border: Border.all(color: statusColor.withValues(alpha: 0.4), width: 0.5),
                    ),
                    child: Text(
                      widget.request.statusCode?.toString() ?? '...',
                      style: TextStyle(color: statusColor, fontSize: 9, fontFamily: 'JetBrains Mono', fontFamilyFallback: const ['monospace'], fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    widget.request.method,
                    style: const TextStyle(color: Color(0xFFE67E22), fontSize: 9, fontFamily: 'JetBrains Mono', fontFamilyFallback: ['monospace'], fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      widget.request.url,
                      style: const TextStyle(
                        color: Color(0xFFCCCCCC),
                        fontSize: 10,
                        fontFamily: 'JetBrains Mono',
                        fontFamilyFallback: ['monospace'],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (widget.request.durationMs != null)
                    Text(
                      '${widget.request.durationMs}ms',
                      style: const TextStyle(color: Color(0xFF5A5A5A), fontSize: 9, fontFamily: 'JetBrains Mono', fontFamilyFallback: ['monospace']),
                    ),
                  const SizedBox(width: 4),
                  Icon(
                    _expanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                    size: 12,
                    color: const Color(0xFF5A5A5A),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_expanded)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 6, 8, 8),
            color: const Color(0xFF0A0705),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'General Info',
                  style: TextStyle(color: Color(0xFF8A8A8A), fontSize: 9, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                _detailRow('Request URL', widget.request.url),
                _detailRow('Request Method', widget.request.method),
                _detailRow('Status Code', widget.request.statusCode?.toString() ?? 'Pending'),
                _detailRow('Duration', widget.request.durationMs != null ? '${widget.request.durationMs}ms' : 'Pending'),
                _detailRow('Timestamp', widget.request.timestamp.toLocal().toString()),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Consumer(
                      builder: (context, ref, child) {
                        return ElevatedButton.icon(
                          onPressed: () {
                            ref.read(chatProvider.notifier).addContextFile(contextFile);
                            ref.read(uiProvider.notifier).setChatVisible(true);
                          },
                          icon: const Icon(Icons.auto_awesome, size: 12, color: Colors.black),
                          label: const Text(
                            'REFER TO AI',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.0,
                              color: Colors.black,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFE67E22),
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            minimumSize: const Size(110, 28),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                            elevation: 1,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        const Divider(height: 1, color: Color(0xFF1E140D)),
      ],
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              '$label:',
              style: const TextStyle(color: Color(0xFF5A5A5A), fontSize: 9, fontFamily: 'JetBrains Mono', fontFamilyFallback: ['monospace']),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(color: Color(0xFFCCCCCC), fontSize: 9, fontFamily: 'JetBrains Mono', fontFamilyFallback: ['monospace']),
            ),
          ),
        ],
      ),
    );
  }
}
