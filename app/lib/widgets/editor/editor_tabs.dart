import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/editor_provider.dart';

class EditorTabs extends ConsumerWidget {
  const EditorTabs({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorProvider);

    if (state.tabs.isEmpty) {
      return const SizedBox(height: 38);
    }

    return Container(
      height: 38,
      decoration: const BoxDecoration(
        color: Color(0xFF0A0705),
        border: Border(bottom: BorderSide(color: Color(0xFF1E140D), width: 1)),
      ),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: state.tabs.length,
        itemBuilder: (context, index) {
          final tab = state.tabs[index];
          final isActive = tab.id == state.activeTabId;
          return _TabItem(
            tabId: tab.id,
            fileName: tab.fileName,
            isActive: isActive,
            isDirty: tab.isDirty,
          );
        },
      ),
    );
  }
}

class _TabItem extends ConsumerStatefulWidget {
  final String tabId;
  final String fileName;
  final bool isActive;
  final bool isDirty;

  const _TabItem({
    required this.tabId,
    required this.fileName,
    required this.isActive,
    required this.isDirty,
  });

  @override
  _TabItemState createState() => _TabItemState();
}

class _TabItemState extends ConsumerState<_TabItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final accentColor = const Color(0xFFE67E22);
    final baseColor = widget.isActive
        ? const Color(0xFF0F0B09)
        : const Color(0xFF0A0705);
    final hoverColor = widget.isActive
        ? const Color(0xFF0F0B09)
        : const Color(0xFF130D0A);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: () =>
            ref.read(editorProvider.notifier).setActiveTab(widget.tabId),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: _hovered ? hoverColor : baseColor,
            border: Border(
              top: BorderSide(
                color: widget.isActive ? accentColor : Colors.transparent,
                width: 2,
              ),
              right: const BorderSide(color: Color(0xFF1E140D), width: 1),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.description_outlined,
                size: 14,
                color: widget.isActive ? accentColor : const Color(0xFF332219),
              ),
              const SizedBox(width: 10),
              Text(
                widget.fileName.toUpperCase(),
                style: TextStyle(
                  color: widget.isActive
                      ? Colors.white
                      : const Color(0xFF332219),
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 20,
                height: 20,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => ref
                        .read(editorProvider.notifier)
                        .closeTab(widget.tabId),
                    behavior: HitTestBehavior.opaque,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (widget.isDirty && !_hovered)
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: accentColor,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: accentColor.withValues(alpha: 0.4),
                                  blurRadius: 4,
                                ),
                              ],
                            ),
                          ),
                        Opacity(
                          opacity: (_hovered || widget.isActive) ? 1.0 : 0.0,
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                              color: _hovered
                                  ? Colors.white.withValues(alpha: 0.1)
                                  : Colors.transparent,
                            ),
                            child: Icon(
                              Icons.close_rounded,
                              size: 13,
                              color: _hovered
                                  ? Colors.white
                                  : (widget.isDirty
                                        ? accentColor
                                        : const Color(0xFF5A5A5A)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
