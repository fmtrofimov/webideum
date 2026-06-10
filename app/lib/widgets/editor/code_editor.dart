import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_code_editor/flutter_code_editor.dart';
import 'package:flutter_highlight/themes/atom-one-dark.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:highlight/languages/all.dart' show allLanguages;
import 'package:flutter_code_editor/src/code_modifiers/insertion.dart';
import '../../providers/chat_provider.dart';
import '../../providers/editor_provider.dart';
import '../../providers/project_provider.dart';
import '../../providers/ui_provider.dart';
import '../../services/lsp_service.dart';

final _languageExtensions = <String, String>{
  'dart': 'dart',
  'js': 'javascript', 'jsx': 'javascript',
  'ts': 'typescript', 'tsx': 'typescript',
  'py': 'python',
  'rb': 'ruby',
  'rs': 'rust',
  'go': 'go',
  'java': 'java',
  'kt': 'kotlin',
  'swift': 'swift',
  'c': 'c', 'cpp': 'cpp',
  'cs': 'csharp',
  'php': 'php',
  'html': 'xml',
  'css': 'css', 'scss': 'css',
  'json': 'json',
  'yaml': 'yaml', 'yml': 'yaml',
  'xml': 'xml',
  'md': 'markdown',
  'sh': 'bash', 'bash': 'bash', 'zsh': 'bash',
};

const _currentLineBackground = Color(0x0AFFFFFF);

final _linePaint = Paint()..color = _currentLineBackground;

class _HighlightController extends CodeController {
  final _currentLine = ValueNotifier<int>(-1);

  _HighlightController({
    required String Function() getText,
    required super.text,
    super.language,
    super.namedSectionParser,
    super.modifiers,
  }) {
    addListener(() {
      final sel = selection;
      if (!sel.isValid || !sel.isCollapsed) return;
      final txt = getText();
      if (txt.isEmpty) return;
      final before = txt.substring(0, sel.baseOffset.clamp(0, txt.length));
      _currentLine.value = '\n'.allMatches(before).length;
    });
  }

  void setAnalysisResult(AnalysisResult result) {
    print('[LSP DEBUG] setAnalysisResult: ${result.issues.length} issues');
    analysisResult = result;
    notifyListeners();
  }

  @override
  void backspace() {
    final sel = selection;
    if (!sel.isValid || !sel.isCollapsed || sel.start <= 0) {
      super.backspace();
      return;
    }

    final pos = sel.start;
    final textBefore = text.substring(0, pos);
    final lastNewline = textBefore.lastIndexOf('\n');
    final lineStart = lastNewline + 1;
    final textOnLineBefore = textBefore.substring(lineStart);

    // If we are in the indentation part of the line (only spaces before cursor)
    if (textOnLineBefore.isNotEmpty && textOnLineBefore.trim().isEmpty) {
      final tabSpaces = params.tabSpaces;
      // If it's a multiple of tabSpaces, and all are spaces, delete tabSpaces
      if (textOnLineBefore.length >= tabSpaces && 
          textOnLineBefore.endsWith(' ' * tabSpaces)) {
        final newText = text.replaceRange(pos - tabSpaces, pos, '');
        value = TextEditingValue(
          text: newText,
          selection: TextSelection.collapsed(offset: pos - tabSpaces),
        );
        return;
      }
    }

    super.backspace();
  }

  @override
  void insertStr(String str) {
    final sel = selection;
    if (!sel.isValid) return;
    
    final newText = text.replaceRange(sel.start, sel.end, str);
    value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: sel.start + str.length),
    );
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    bool? withComposing,
  }) {
    final span = super.buildTextSpan(
      context: context,
      style: style,
      withComposing: withComposing,
    );
    return _applyCurrentLineBackground(span, style ?? const TextStyle());
  }

  TextSpan _applyCurrentLineBackground(TextSpan span, TextStyle rootStyle) {
    final line = _currentLine.value;
    if (line < 0) return span;
    return _buildWithLineHighlight(span, line, 0, rootStyle);
  }

  TextSpan _buildWithLineHighlight(
    TextSpan span,
    int targetLine,
    int currentLine,
    TextStyle rootStyle,
  ) {
    int runningLine = currentLine;
    final newChildren = <InlineSpan>[];

    if (span.children != null) {
      for (final child in span.children!) {
        if (child is! TextSpan) {
          newChildren.add(child);
          continue;
        }
        final processed = _buildWithLineHighlight(
          child, targetLine, runningLine, rootStyle,
        );
        runningLine = _countLines(child.text ?? '') + runningLine;

        if (processed.children != null) {
          newChildren.addAll(processed.children!);
        } else {
          newChildren.add(processed);
        }
      }
    }

    if (span.text != null) {
      final isTarget = runningLine == targetLine;
      final text = span.text!;

      if (text.contains('\n')) {
        final lines = text.split('\n');
        final resultSpans = <TextSpan>[];
        var current = currentLine;

        for (var i = 0; i < lines.length; i++) {
          final isCurrentLineTarget = current == targetLine;
          final lineStyle = span.style ?? rootStyle;
          final bgStyle = isCurrentLineTarget
              ? lineStyle.copyWith(background: _linePaint)
              : lineStyle;
          resultSpans.add(TextSpan(
            text: lines[i],
            style: bgStyle,
          ));
          if (i < lines.length - 1) {
            resultSpans.add(const TextSpan(text: '\n'));
          }
          current++;
        }

        return TextSpan(children: resultSpans);
      }

      if (isTarget) {
        final lineStyle = span.style ?? rootStyle;
        return TextSpan(
          text: text,
          style: lineStyle.copyWith(background: _linePaint),
          children: span.children,
        );
      }
    }

    return TextSpan(
      text: span.text,
      style: span.style,
      children: newChildren.isEmpty ? null : newChildren,
    );
  }

  static int _countLines(String s) {
    int count = 0;
    for (var i = 0; i < s.length; i++) {
      if (s[i] == '\n') count++;
    }
    return count;
  }
}

class CodeEditor extends ConsumerStatefulWidget {
  const CodeEditor({super.key});

  @override
  ConsumerState<CodeEditor> createState() => _CodeEditorState();
}

class _CodeEditorState extends ConsumerState<CodeEditor> {
  _HighlightController? _controller;
  TextSelection? _lastNonCollapsedSelection;
  final FocusNode _focusNode = FocusNode();
  OverlayEntry? _contextMenuEntry;
  OverlayEntry? _errorTooltipEntry;
  bool _shiftPressed = false;
  Offset _mousePosition = Offset.zero;

  List<Map<String, dynamic>> _suggestions = [];
  int _selectedIndex = 0;
  Timer? _debounceTimer;
  bool _showSuggestions = false;
  String _lastText = '';

  // Underline overlay key
  final GlobalKey _editorAreaKey = GlobalKey();
  double _scrollOffsetY = 0;

  static const double _gutterWidth = 80.0;
  static const double _lineHeight = 14.0 * 1.6; // fontSize × lineHeight

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (!mounted || _controller == null) return false;

    final isShift = event.logicalKey == LogicalKeyboardKey.shiftLeft || 
                    event.logicalKey == LogicalKeyboardKey.shiftRight;

    if (event is KeyDownEvent) {
      if (isShift && !_shiftPressed) {
        _shiftPressed = true;
        _showContextMenu(context, _mousePosition);
        return true;
      }
    } else if (event is KeyUpEvent) {
      if (isShift) {
        _shiftPressed = false;
      }
    }
    return false;
  }

  void _hideContextMenu() {
    _contextMenuEntry?.remove();
    _contextMenuEntry = null;
  }

  void _showContextMenu(BuildContext context, Offset position) {
    _hideContextMenu();
    final tab = ref.read(editorProvider).activeTab;
    if (tab == null || _controller == null) return;

    if (_lastNonCollapsedSelection != null && _controller!.selection.isCollapsed) {
      _controller!.selection = _lastNonCollapsedSelection!;
    }

    final selection = _controller!.selection;
    final hasSelection = selection.isValid && !selection.isCollapsed;
    
    final text = _controller!.text;
    final start = selection.start.clamp(0, text.length);
    final end = selection.end.clamp(0, text.length);
    final selectedText = hasSelection ? text.substring(start, end) : '';

    final size = MediaQuery.of(context).size;
    
    Offset actualPos = position;
    if (actualPos == Offset.zero) {
      final RenderBox? rb = context.findRenderObject() as RenderBox?;
      if (rb != null) {
        actualPos = rb.localToGlobal(Offset(rb.size.width / 2, rb.size.height / 3));
      }
    }

    double left = actualPos.dx;
    double top = actualPos.dy;

    if (left + 220 > size.width) left = size.width - 230;
    if (top + 160 > size.height) top = size.height - 170;

    final hoveredItem = ValueNotifier<String?>(null);

    bool handleRelease(KeyEvent event) {
      if (event is KeyUpEvent && (event.logicalKey == LogicalKeyboardKey.shiftLeft || event.logicalKey == LogicalKeyboardKey.shiftRight)) {
        HardwareKeyboard.instance.removeHandler(handleRelease);
        final item = hoveredItem.value;
        if (item != null) {
          if (item == 'ASK AI EXPERT') {
            _sendToAi(tab, selectedText);
          } else if (item == 'GO TO DEFINITION') {
            _goToDefinition(tab);
          } else if (item == 'REFORMAT CODE') {
            _formatCode(tab);
          }
        }
        _hideContextMenu();
        return true;
      }
      return false;
    }

    HardwareKeyboard.instance.addHandler(handleRelease);

    _contextMenuEntry = OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: () {
                HardwareKeyboard.instance.removeHandler(handleRelease);
                _hideContextMenu();
              },
              onSecondaryTap: () {
                HardwareKeyboard.instance.removeHandler(handleRelease);
                _hideContextMenu();
              },
              onPanStart: (_) {
                HardwareKeyboard.instance.removeHandler(handleRelease);
                _hideContextMenu();
              },
              behavior: HitTestBehavior.opaque,
              child: Container(color: Colors.transparent),
            ),
          ),
          Positioned(
            left: left,
            top: top,
            child: Material(
              type: MaterialType.transparency,
              child: Container(
                width: 220,
                decoration: BoxDecoration(
                  color: const Color(0xFF0F0B09).withValues(alpha: 0.98),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF1E140D), width: 1),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.5),
                      blurRadius: 40,
                      spreadRadius: -10,
                      offset: const Offset(0, 20),
                    ),
                    BoxShadow(
                      color: const Color(0xFFE67E22).withValues(alpha: 0.08),
                      blurRadius: 60,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (hasSelection) ...[
                      _buildMenuItem(
                        icon: Icons.auto_awesome,
                        label: 'ASK AI EXPERT',
                        iconColor: const Color(0xFFE67E22),
                        onHoverChanged: (hovered) {
                          if (hovered) {
                            hoveredItem.value = 'ASK AI EXPERT';
                          } else if (hoveredItem.value == 'ASK AI EXPERT') {
                            hoveredItem.value = null;
                          }
                        },
                        onTap: () {
                          HardwareKeyboard.instance.removeHandler(handleRelease);
                          _hideContextMenu();
                          _sendToAi(tab, selectedText);
                        },
                      ),
                      const Divider(height: 1, color: Color(0xFF1E140D), indent: 16, endIndent: 16),
                      _buildMenuItem(
                        icon: Icons.north_east_rounded,
                        label: 'GO TO DEFINITION',
                        onHoverChanged: (hovered) {
                          if (hovered) {
                            hoveredItem.value = 'GO TO DEFINITION';
                          } else if (hoveredItem.value == 'GO TO DEFINITION') {
                            hoveredItem.value = null;
                          }
                        },
                        onTap: () {
                          HardwareKeyboard.instance.removeHandler(handleRelease);
                          _hideContextMenu();
                          _goToDefinition(tab);
                        },
                      ),
                    ],
                    _buildMenuItem(
                      icon: Icons.format_paint_rounded,
                      label: 'REFORMAT CODE',
                      onHoverChanged: (hovered) {
                        if (hovered) {
                          hoveredItem.value = 'REFORMAT CODE';
                        } else if (hoveredItem.value == 'REFORMAT CODE') {
                          hoveredItem.value = null;
                        }
                      },
                      onTap: () {
                        HardwareKeyboard.instance.removeHandler(handleRelease);
                        _hideContextMenu();
                        _formatCode(tab);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );

    Overlay.of(context).insert(_contextMenuEntry!);
  }

  Widget _buildMenuItem({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    required ValueChanged<bool> onHoverChanged,
    Color? iconColor,
  }) {
    return _MenuActionWrapper(
      icon: icon,
      label: label,
      onTap: onTap,
      onHoverChanged: onHoverChanged,
      iconColor: iconColor,
    );
  }

  void _sendToAi(dynamic tab, String selectedText) {
    if (selectedText.isEmpty) return;
    
    final selection = _controller?.selection;
    if (selection == null || !selection.isValid) return;
    
    final text = _controller!.text;
    final startOffset = selection.start.clamp(0, text.length);
    final textBefore = text.substring(0, startOffset);
    final startLine = '\n'.allMatches(textBefore).length + 1;
    
    final lineCount = '\n'.allMatches(selectedText).length + 1;
    final endLine = startLine + lineCount - 1;

    ref.read(chatProvider.notifier).addCodeSelectionAsContext(
      tab.filePath,
      selectedText,
      startLine,
      endLine,
    );

    ref.read(uiProvider.notifier).setChatVisible(true);
  }

  void _goToDefinition(dynamic tab) async {
    final provider = ref.read(editorProvider);
    if (provider.activeTab == null) return;
    final result = await LspService.instance.goToDefinition(
      tab.filePath, provider.cursorLine, provider.cursorColumn,
    );
    if (result == null) return;
    try {
      final uri = result['uri'] as String?;
      if (uri != null) {
        final fileUri = Uri.parse(uri);
        final filePath = fileUri.toFilePath(windows: false);
        final content = await ref.read(projectProvider.notifier).readFile(filePath);
        ref.read(editorProvider.notifier).openFile(
          filePath, filePath.split('/').last, content,
        );
      }
    } catch (_) {}
  }

  void _formatCode(dynamic tab) async {
    final formatted = await LspService.instance.format(tab.filePath, tab.content);
    if (formatted != null && formatted != tab.content) {
      ref.read(editorProvider.notifier).updateContent(tab.id, formatted);
    }
  }

  void _showErrorTooltip(String message, Offset globalPosition) {
    _hideErrorTooltip();
    final overlay = Overlay.of(context);
    _errorTooltipEntry = OverlayEntry(
      builder: (ctx) {
        final screenSize = MediaQuery.of(ctx).size;
        const tooltipWidth = 320.0;
        double left = globalPosition.dx + 12;
        if (left + tooltipWidth > screenSize.width - 12) {
          left = globalPosition.dx - tooltipWidth - 12;
        }
        double top = globalPosition.dy - 44;
        if (top < 8) top = globalPosition.dy + 20;
        return Positioned(
          left: left,
          top: top,
          child: Material(
            type: MaterialType.transparency,
            child: Container(
              width: tooltipWidth,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF1A0D07),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFE53935).withValues(alpha: 0.6), width: 1),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.6),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                  BoxShadow(
                    color: const Color(0xFFE53935).withValues(alpha: 0.12),
                    blurRadius: 24,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.error_outline_rounded, color: Color(0xFFE53935), size: 14),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      message,
                      style: const TextStyle(
                        color: Color(0xFFFFCDD2),
                        fontSize: 12,
                        fontFamily: 'JetBrains Mono',
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    overlay.insert(_errorTooltipEntry!);
  }

  void _hideErrorTooltip() {
    _errorTooltipEntry?.remove();
    _errorTooltipEntry = null;
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _hideContextMenu();
    _hideErrorTooltip();
    _controller?.dispose();
    _focusNode.dispose();
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(editorProvider);
    final tab = state.activeTab;

    if (tab == null) {
      return const SizedBox.shrink();
    }

    final ext = tab.fileName.contains('.')
        ? tab.fileName.split('.').last.toLowerCase()
        : '';
    final langId = _languageExtensions[ext] ?? 'plaintext';

    if (_controller == null || _controller!.value.text != tab.content) {
      try {
        _controller?.dispose();
      } catch (_) {}

      _controller = _HighlightController(
        getText: () => tab.content,
        text: tab.content,
        language: allLanguages[langId],
        namedSectionParser: const BracketsStartEndNamedSectionParser(),
        modifiers: [
          const _SmartIndentModifier(),
          const TabModifier(),
          InsertionCodeModifier.parentheses,
          InsertionCodeModifier.brackets,
          InsertionCodeModifier.braces,
          InsertionCodeModifier.doubleQuotes,
          InsertionCodeModifier.singleQuotes,
          InsertionCodeModifier.backticks,
          const CloseBlockModifier(),
        ],
      );
      _controller!.addListener(_onCodeChanged);
    }

    final fileErrors = state.lspErrors
        .where((e) => e.filePath == tab.filePath && e.severity == 'Error')
        .toList();
    print('[LSP DEBUG] build: tabFilePath=${tab.filePath} lspErrors total=${state.lspErrors.length} fileErrors=${fileErrors.length}');
    final issues = fileErrors.map((e) {
      return Issue(
        line: (e.line - 1).clamp(0, 999999),
        message: e.message,
        type: e.severity == 'Error' ? IssueType.error : IssueType.warning,
      );
    }).toList();

    if (_controller != null) {
      final result = AnalysisResult(issues: issues);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controller != null) {
          _controller!.setAnalysisResult(result);
        }
      });
    }

    final mainEditor = Shortcuts(
      shortcuts: {
        LogicalKeySet(LogicalKeyboardKey.backspace): const _BackspaceIntent(),
      },
      child: Actions(
        actions: {
          _BackspaceIntent: CallbackAction<_BackspaceIntent>(
            onInvoke: (intent) {
              _controller?.backspace();
              return null;
            },
          ),
        },
        child: Listener(
          onPointerHover: (event) => _mousePosition = event.position,
          onPointerMove: (event) => _mousePosition = event.position,
          onPointerDown: (event) {
            _mousePosition = event.position;
            _hideContextMenu();
            if (event.buttons == 1) {
              _lastNonCollapsedSelection = null;
            }
            if (event.buttons == 2) {
              _showContextMenu(context, event.position);
            }
          },
          child: Focus(
            onKeyEvent: (node, event) {
              if (event is KeyDownEvent) {
                if (_showSuggestions && _suggestions.isNotEmpty) {
                  if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
                    setState(() {
                      _selectedIndex = (_selectedIndex + 1) % _suggestions.length;
                    });
                    return KeyEventResult.handled;
                  }
                  if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
                    setState(() {
                      _selectedIndex = (_selectedIndex - 1 + _suggestions.length) % _suggestions.length;
                    });
                    return KeyEventResult.handled;
                  }
                  if (event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.tab) {
                    _insertSuggestion(_suggestions[_selectedIndex]);
                    return KeyEventResult.handled;
                  }
                  if (event.logicalKey == LogicalKeyboardKey.escape) {
                    setState(() {
                      _showSuggestions = false;
                    });
                    return KeyEventResult.handled;
                  }
                }
              }
              return KeyEventResult.ignored;
            },
            child: Theme(
              data: Theme.of(context).copyWith(
                textSelectionTheme: TextSelectionThemeData(
                  selectionColor: const Color(0xFFE67E22).withValues(alpha: 0.3),
                  selectionHandleColor: const Color(0xFFE67E22),
                ),
              ),
              child: CodeTheme(
                data: CodeThemeData(styles: atomOneDarkTheme),
                child: CodeField(
                  focusNode: _focusNode,
                  padding: const EdgeInsets.only(bottom: 64, top: 0),
                  expands: true,
                  controller: _controller!,
                  textStyle: const TextStyle(
                    fontFamily: 'JetBrains Mono',
                    fontFamilyFallback: [
                      'SF Mono',
                      'Fira Code',
                      'Cascadia Code',
                      'Menlo',
                      'Consolas',
                      'monospace',
                    ],
                    fontSize: 14,
                    height: 1.6,
                    leadingDistribution: TextLeadingDistribution.even,
                    textBaseline: TextBaseline.alphabetic,
                    letterSpacing: 0.2,
                  ),
                  gutterStyle: const GutterStyle(
                    showLineNumbers: true,
                    showErrors: true,
                    showFoldingHandles: false,
                    errorPopupTextStyle: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontFamily: 'JetBrains Mono',
                    ),
                    margin: 12,
                    width: 80,
                    textStyle: TextStyle(
                      color: Color(0xFF5A5A5A),
                      fontSize: 12,
                      height: 1.6,
                      leadingDistribution: TextLeadingDistribution.even,
                      textBaseline: TextBaseline.alphabetic,
                      fontFamily: 'JetBrains Mono',
                      fontFamilyFallback: [
                        'SF Mono',
                        'Fira Code',
                        'Cascadia Code',
                        'Menlo',
                        'Consolas',
                        'monospace',
                      ],
                    ),
                    background: Color(0xFF0A0705),
                  ),
                  background: const Color(0xFF0A0705),
                  cursorColor: const Color(0xFFE67E22),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    // Build the error underline overlay — only execution-blocking errors
    final errorsForFile = state.lspErrors
        .where((e) => e.filePath == tab.filePath && e.severity == 'Error')
        .toList();

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        final pixels = notification.metrics.pixels;
        if (_scrollOffsetY != pixels) {
          // defer to avoid setState during build
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => _scrollOffsetY = pixels);
          });
        }
        return false;
      },
      child: Stack(
        children: [
          Positioned.fill(child: mainEditor),
          // Inline error underlines + hover tooltip
          if (errorsForFile.isNotEmpty)
            Positioned.fill(
              key: _editorAreaKey,
              child: IgnorePointer(
                ignoring: false,
                child: _ErrorUnderlineOverlay(
                  errors: errorsForFile,
                  gutterWidth: _gutterWidth,
                  lineHeight: _lineHeight,
                  scrollOffset: _scrollOffsetY,
                  controller: _controller,
                  onHoverError: (msg, pos) {
                    if (msg != null) {
                      _showErrorTooltip(msg, pos!);
                    } else {
                      _hideErrorTooltip();
                    }
                  },
                ),
              ),
            ),
          if (_showSuggestions && _suggestions.isNotEmpty)
            Positioned(
              right: 16,
              bottom: 16,
              child: _buildSuggestionsPanel(),
            ),
        ],
      ),
    );
  }

  void _onCodeChanged() {
    if (!mounted || _controller == null) return;
    final tab = ref.read(editorProvider).activeTab;
    if (tab == null) return;

    final code = _controller!.text;
    final comp = _controller!.value;
    final selection = comp.selection;
    final caretOffset = selection.baseOffset;

    if (selection.isValid && !selection.isCollapsed) {
      _lastNonCollapsedSelection = selection;
    }

    final textBefore = code.substring(0, caretOffset.clamp(0, code.length));
    final line = '\n'.allMatches(textBefore).length + 1;
    final lastNewline = textBefore.lastIndexOf('\n');
    final col = caretOffset - (lastNewline == -1 ? 0 : lastNewline + 1) + 1;

    ref.read(editorProvider.notifier).setCursorPosition(line, col);

    if (code != tab.content) {
      ref.read(editorProvider.notifier).updateContent(tab.id, code);
    }

    if (code != _lastText) {
      _lastText = code;
      _triggerAutocomplete(tab.filePath, code, line, col);
    } else {
      setState(() {
        _showSuggestions = false;
      });
    }
  }

  void _triggerAutocomplete(String filePath, String code, int line, int col) {
    _debounceTimer?.cancel();
    
    final selection = _controller?.selection;
    if (selection == null || !selection.isCollapsed || selection.baseOffset <= 0) {
      setState(() {
        _showSuggestions = false;
      });
      return;
    }
    
    final caret = selection.baseOffset;
    final charBefore = code[caret - 1];
    
    final isTrigger = RegExp(r'[a-zA-Z0-9_\.\$\>]').hasMatch(charBefore);
    if (!isTrigger) {
      setState(() {
        _showSuggestions = false;
      });
      return;
    }
    
    _debounceTimer = Timer(const Duration(milliseconds: 150), () async {
      if (!mounted) return;
      final results = await LspService.instance.complete(filePath, code, line, col);
      if (!mounted) return;
      
      setState(() {
        _suggestions = results;
        _selectedIndex = 0;
        _showSuggestions = results.isNotEmpty;
      });
    });
  }

  void _insertSuggestion(Map<String, dynamic> suggestion) {
    if (_controller == null) return;
    
    final selection = _controller!.selection;
    if (!selection.isValid) return;
    
    final text = _controller!.text;
    final caretOffset = selection.baseOffset;
    
    var wordStart = caretOffset;
    while (wordStart > 0) {
      final char = text[wordStart - 1];
      if (RegExp(r'[a-zA-Z0-9_]').hasMatch(char)) {
        wordStart--;
      } else {
        break;
      }
    }
    
    final insertText = (suggestion['insertText'] as String?) ?? (suggestion['label'] as String? ?? '');
    final newText = text.replaceRange(wordStart, caretOffset, insertText);
    
    final newCaretOffset = wordStart + insertText.length;
    
    _controller!.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newCaretOffset),
    );
    
    setState(() {
      _suggestions = [];
      _showSuggestions = false;
    });
  }

  Widget _buildSuggestionsPanel() {
    return Container(
      width: 260,
      decoration: BoxDecoration(
        color: const Color(0xFF0F0B09).withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF1E140D), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: const Color(0xFFE67E22).withValues(alpha: 0.05),
            blurRadius: 30,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFF1E140D), width: 1)),
            ),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome, size: 10, color: Color(0xFFE67E22)),
                const SizedBox(width: 6),
                const Text(
                  'COMPLETIONS',
                  style: TextStyle(
                    color: Color(0xFFE67E22),
                    fontSize: 8,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
                const Spacer(),
                Text(
                  '${_selectedIndex + 1}/${_suggestions.length}',
                  style: const TextStyle(
                    color: Color(0xFF5A5A5A),
                    fontSize: 8,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 160),
            child: ListView.builder(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: _suggestions.length,
              itemBuilder: (context, index) {
                final item = _suggestions[index];
                final isSelected = index == _selectedIndex;
                final label = (item['label'] as String?) ?? '';
                final detail = (item['detail'] as String?) ?? '';
                
                return GestureDetector(
                  onTap: () => _insertSuggestion(item),
                  child: Container(
                    color: isSelected ? const Color(0xFF1E140D) : Colors.transparent,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Row(
                      children: [
                        Icon(
                          _getCompletionIcon(item['kind'] as int?),
                          size: 11,
                          color: isSelected ? const Color(0xFFE67E22) : const Color(0xFF8C8C8C),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                label,
                                style: TextStyle(
                                  color: isSelected ? Colors.white : const Color(0xFFCCCCCC),
                                  fontSize: 11,
                                  fontFamily: 'JetBrains Mono',
                                  fontFamilyFallback: const ['monospace'],
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (detail.isNotEmpty && isSelected) ...[
                                const SizedBox(height: 2),
                                Text(
                                  detail,
                                  style: const TextStyle(
                                    color: Color(0xFF8C8C8C),
                                    fontSize: 8,
                                    fontFamily: 'JetBrains Mono',
                                    fontFamilyFallback: ['monospace'],
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Color(0xFF1E140D), width: 1)),
            ),
            child: const Text(
              '↑↓ select  •  Tab/Enter insert  •  Esc close',
              style: TextStyle(
                color: Color(0xFF5A5A5A),
                fontSize: 7.5,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }

  IconData _getCompletionIcon(int? kind) {
    if (kind == null) return Icons.code_rounded;
    switch (kind) {
      case 1:
        return Icons.text_fields_rounded;
      case 2:
      case 3:
      case 4:
        return Icons.functions_rounded;
      case 5:
      case 6:
        return Icons.polyline_rounded;
      case 7:
      case 12:
        return Icons.class_rounded;
      case 8:
        return Icons.view_module_rounded;
      case 9:
        return Icons.settings_applications_rounded;
      case 10:
      case 11:
      case 13:
        return Icons.list_rounded;
      case 14:
        return Icons.vpn_key_rounded;
      case 15:
        return Icons.align_horizontal_left_rounded;
      default:
        return Icons.code_rounded;
    }
  }
}

class _BackspaceIntent extends Intent {
  const _BackspaceIntent();
}

class _MenuActionWrapper extends StatefulWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final ValueChanged<bool> onHoverChanged;
  final Color? iconColor;

  const _MenuActionWrapper({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.onHoverChanged,
    this.iconColor,
  });

  @override
  State<_MenuActionWrapper> createState() => _MenuActionWrapperState();
}

class _MenuActionWrapperState extends State<_MenuActionWrapper> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        setState(() => _hovered = true);
        widget.onHoverChanged(true);
      },
      onExit: (_) {
        setState(() => _hovered = false);
        widget.onHoverChanged(false);
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: _hovered ? const Color(0xFF1E140D) : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              Icon(widget.icon, size: 14, color: widget.iconColor ?? const Color(0xFF969696)),
              const SizedBox(width: 12),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 11, 
                  color: widget.iconColor != null ? Colors.white : ( _hovered ? Colors.white : const Color(0xFF5C4033)),
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.0,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SmartIndentModifier extends CodeModifier {
  const _SmartIndentModifier() : super('\n');

  @override
  TextEditingValue? updateString(
    String text,
    TextSelection sel,
    EditorParams params,
  ) {
    // Find the beginning of the current line
    int lineStart = text.lastIndexOf('\n', sel.start - 1);
    
    // Find the end of the indentation on the current line
    int indentEnd = lineStart + 1;
    while (indentEnd < text.length && (text[indentEnd] == ' ' || text[indentEnd] == '\t')) {
      indentEnd++;
    }
    
    String indent = text.substring(lineStart + 1, indentEnd);
    
    // Check if we should add extra indent (after { or :)
    // Scanning backwards from the cursor to find the last non-whitespace character on the line
    String? lastChar;
    for (int k = sel.start - 1; k > lineStart; k--) {
      if (text[k] != ' ' && text[k] != '\t') {
        lastChar = text[k];
        break;
      }
    }

    if (lastChar == ':' || lastChar == '{') {
      // Add one more level of indentation
      // If the current indent uses tabs, add a tab. Otherwise add spaces.
      if (indent.contains('\t')) {
        indent += '\t';
      } else {
        indent += ' ' * params.tabSpaces;
      }
    }

    final insert = '\n$indent';
    return replace(text, sel.start, sel.end, insert);
  }
}

// ---------------------------------------------------------------------------
// Error underline overlay
// ---------------------------------------------------------------------------

class _ErrorUnderlineOverlay extends StatefulWidget {
  final List<dynamic> errors;
  final double gutterWidth;
  final double lineHeight;
  final double scrollOffset;
  final _HighlightController? controller;
  final void Function(String? message, Offset? position) onHoverError;

  const _ErrorUnderlineOverlay({
    required this.errors,
    required this.gutterWidth,
    required this.lineHeight,
    required this.scrollOffset,
    required this.controller,
    required this.onHoverError,
  });

  @override
  State<_ErrorUnderlineOverlay> createState() => _ErrorUnderlineOverlayState();
}

class _ErrorUnderlineOverlayState extends State<_ErrorUnderlineOverlay> {
  int? _hoveredLineIndex;

  double _getCharWidth() {
    final tp = TextPainter(
      text: const TextSpan(
        text: 'a',
        style: TextStyle(
          fontFamily: 'JetBrains Mono',
          fontSize: 14,
          letterSpacing: 0.2,
          fontFamilyFallback: [
            'SF Mono',
            'Fira Code',
            'Cascadia Code',
            'Menlo',
            'Consolas',
            'monospace',
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    return tp.width;
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      opaque: false,
      onHover: (event) {
        final lineHeight = widget.lineHeight;
        // Text is offset by 18.0 vertically due to contentPadding, and 8.0 horizontally due to Container padding
        final adjustedY = event.localPosition.dy + widget.scrollOffset - 18.0;
        final charWidth = _getCharWidth();

        int? foundIdx;
        for (var i = 0; i < widget.errors.length; i++) {
          final err = widget.errors[i];
          final lineIndex = (err.line as int) - 1;
          final lineTop = lineIndex * lineHeight;
          final lineBottom = lineTop + lineHeight;
          if (adjustedY >= lineTop && adjustedY < lineBottom) {
            // Text area starts at widget.gutterWidth + 8.0
            final startCol = err.column as int;
            var endCol = err.endColumn as int;
            if (endCol <= startCol) {
              endCol = startCol + 1;
            }
            final startX = widget.gutterWidth + 8.0 + (startCol - 1) * charWidth;
            final endX = widget.gutterWidth + 8.0 + (endCol - 1) * charWidth;

            // Allow 8px hover padding left/right
            if (event.localPosition.dx >= startX - 8.0 && event.localPosition.dx <= endX + 8.0) {
              foundIdx = i;
              break;
            }
          }
        }

        if (foundIdx != _hoveredLineIndex) {
          setState(() => _hoveredLineIndex = foundIdx);
          if (foundIdx != null) {
            widget.onHoverError(
              widget.errors[foundIdx].message as String,
              event.position,
            );
          } else {
            widget.onHoverError(null, null);
          }
        }
      },
      onExit: (_) {
        setState(() => _hoveredLineIndex = null);
        widget.onHoverError(null, null);
      },
      child: ClipRect(
        child: CustomPaint(
          painter: _ErrorUnderlinePainter(
            errors: widget.errors,
            gutterWidth: widget.gutterWidth,
            lineHeight: widget.lineHeight,
            hoveredLineIndex: _hoveredLineIndex,
            scrollOffset: widget.scrollOffset,
            charWidth: _getCharWidth(),
          ),
        ),
      ),
    );
  }
}

class _ErrorUnderlinePainter extends CustomPainter {
  final List<dynamic> errors;
  final double gutterWidth;
  final double lineHeight;
  final int? hoveredLineIndex;
  final double scrollOffset;
  final double charWidth;

  static final _errorPaint = Paint()
    ..color = const Color(0xFFE53935)
    ..strokeWidth = 1.5
    ..style = PaintingStyle.stroke;

  static final _errorHighlightPaint = Paint()
    ..color = const Color(0xFFE53935).withAlpha(18)
    ..style = PaintingStyle.fill;

  _ErrorUnderlinePainter({
    required this.errors,
    required this.gutterWidth,
    required this.lineHeight,
    required this.hoveredLineIndex,
    required this.scrollOffset,
    required this.charWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    // Shift everything horizontally by 8.0 (Container padding)
    // and vertically by 18.0 (TextField contentPadding) minus scrollOffset
    canvas.translate(8.0, 18.0 - scrollOffset);

    for (var i = 0; i < errors.length; i++) {
      final err = errors[i];
      final lineIndex = (err.line as int) - 1;

      final lineTop = lineIndex * lineHeight;
      final underlineY = lineTop + lineHeight - 3;

      final startCol = err.column as int;
      var endCol = err.endColumn as int;
      if (endCol <= startCol) {
        endCol = startCol + 1;
      }

      final startX = gutterWidth + (startCol - 1) * charWidth;
      final endX = gutterWidth + (endCol - 1) * charWidth;

      // Hover background highlight
      if (i == hoveredLineIndex) {
        canvas.drawRect(
          Rect.fromLTRB(startX, lineTop, endX, lineTop + lineHeight),
          _errorHighlightPaint,
        );
      }

      // Wavy red underline
      _drawWavy(canvas, _errorPaint, startX, endX, underlineY);
    }

    canvas.restore();
  }

  void _drawWavy(Canvas canvas, Paint paint, double startX, double endX, double y) {
    const amplitude = 1.8;
    const period = 6.0;
    final path = Path();
    path.moveTo(startX, y);
    var x = startX;
    var goingUp = true;
    while (x < endX) {
      final nextX = (x + period / 2).clamp(startX, endX);
      final controlY = goingUp ? y - amplitude : y + amplitude;
      path.quadraticBezierTo((x + nextX) / 2, controlY, nextX, y);
      x = nextX;
      goingUp = !goingUp;
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_ErrorUnderlinePainter old) =>
      old.errors != errors ||
      old.hoveredLineIndex != hoveredLineIndex ||
      old.scrollOffset != scrollOffset ||
      old.gutterWidth != gutterWidth ||
      old.charWidth != charWidth;
}

