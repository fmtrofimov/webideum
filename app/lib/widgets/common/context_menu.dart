import 'package:flutter/material.dart';

class ContextMenuAction {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const ContextMenuAction({
    required this.label,
    required this.icon,
    required this.onTap,
  });
}

class CustomContextMenu extends StatefulWidget {
  final List<ContextMenuAction> actions;
  final Widget child;

  const CustomContextMenu({
    super.key,
    required this.actions,
    required this.child,
  });

  @override
  State<CustomContextMenu> createState() => _CustomContextMenuState();
}

class _CustomContextMenuState extends State<CustomContextMenu> {
  void _showMenu(BuildContext context, Offset position) {
    showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx, position.dy,
        position.dx + 1, position.dy + 1,
      ),
      items: widget.actions.map((action) {
        return PopupMenuItem<String>(
          onTap: action.onTap,
          child: Row(
            children: [
              Icon(action.icon, size: 16, color: const Color(0xFFCCCCCC)),
              const SizedBox(width: 8),
              Text(action.label),
            ],
          ),
        );
      }).toList(),
      color: const Color(0xFF252526),
      surfaceTintColor: Colors.transparent,
      elevation: 4,
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onSecondaryTapUp: (details) {
        _showMenu(context, details.globalPosition);
      },
      child: widget.child,
    );
  }
}
