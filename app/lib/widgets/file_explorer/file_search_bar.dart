import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/project_provider.dart';

class FileSearchBar extends ConsumerStatefulWidget {
  const FileSearchBar({super.key});

  @override
  ConsumerState<FileSearchBar> createState() => _FileSearchBarState();
}

class _FileSearchBarState extends ConsumerState<FileSearchBar> {
  late final TextEditingController _controller;
  Timer? _debounceTimer;
  bool _isSearching = false;

  @override
  void initState() {
    super.initState();
    final currentQuery = ref.read(projectProvider).searchQuery;
    _controller = TextEditingController(text: currentQuery);
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    setState(() {
      _isSearching = true;
    });
    if (_debounceTimer?.isActive ?? false) _debounceTimer!.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) {
        ref.read(projectProvider.notifier).setSearchQuery(value);
        setState(() {
          _isSearching = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(projectProvider.select((s) => s.searchQuery));
    if (query != _controller.text && !_isSearching) {
      _controller.text = query;
    }

    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: const Color(0xFF0F0B09),
      child: TextField(
        controller: _controller,
        onChanged: _onChanged,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w400,
          letterSpacing: 0.5,
        ),
        cursorColor: const Color(0xFFE67E22),
        decoration: InputDecoration(
          hintText: 'SEARCH...',
          hintStyle: const TextStyle(
            color: Color(0xFF5A5A5A), 
            fontSize: 10, 
            fontWeight: FontWeight.bold,
            letterSpacing: 1.5,
          ),
          filled: true,
          fillColor: const Color(0xFF1A120B),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
          prefixIcon: _isSearching
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: Center(
                    child: SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.5,
                        valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFE67E22)),
                      ),
                    ),
                  ),
                )
              : const Icon(Icons.search_rounded, size: 14, color: Color(0xFF5A5A5A)),
          suffixIcon: query.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close_rounded, size: 14, color: Color(0xFF5A5A5A)),
                  onPressed: () {
                    _debounceTimer?.cancel();
                    _controller.clear();
                    ref.read(projectProvider.notifier).setSearchQuery('');
                    setState(() {
                      _isSearching = false;
                    });
                  },
                  hoverColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  splashColor: Colors.transparent,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                )
              : null,
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Color(0xFF2B2B2B), width: 1),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Color(0xFFE67E22), width: 1),
          ),
        ),
      ),
    );
  }
}
