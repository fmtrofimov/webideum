import 'package:flutter/material.dart';
import '../../models/chat_message.dart';

class ContextPill extends StatelessWidget {
  final ContextFile file;
  final VoidCallback onRemove;

  const ContextPill({
    super.key,
    required this.file,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF2A2D2E),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0xFF3C3C3C)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.description, size: 12, color: Color(0xFF4EC9B0)),
          const SizedBox(width: 4),
          Text(
            file.description,
            style: const TextStyle(
              color: Color(0xFFCCCCCC),
              fontSize: 11,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onRemove,
            child: const Icon(
              Icons.close,
              size: 12,
              color: Color(0xFF6A6A6A),
            ),
          ),
        ],
      ),
    );
  }
}
