import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/editor_provider.dart';
import '../providers/project_provider.dart';
import '../services/lsp_service.dart';
import '../providers/ui_provider.dart';
import '../widgets/editor/code_editor.dart';
import '../widgets/editor/editor_tabs.dart';
import '../widgets/editor/status_bar.dart';
import '../widgets/file_explorer/file_tree.dart';
import '../widgets/file_explorer/file_search_bar.dart';
import '../widgets/browser/webview_panel.dart';
import '../widgets/chat/chat_panel.dart';

class WorkspaceScreen extends ConsumerStatefulWidget {
  const WorkspaceScreen({super.key});

  @override
  ConsumerState<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends ConsumerState<WorkspaceScreen> with SingleTickerProviderStateMixin {
  late AnimationController _startupController;
  late Animation<double> _waveAnimation;
  StreamSubscription? _diagnosticsSubscription;

  @override
  void initState() {
    super.initState();
    _startupController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500),
    );

    _waveAnimation = Tween<double>(begin: 1.5, end: -0.5).animate(
      CurvedAnimation(parent: _startupController, curve: Curves.easeInOutQuart),
    );

    _startupController.forward();

    // Reset singleton so the typed StreamController is always freshly created.
    LspService.resetInstance();

    _diagnosticsSubscription = LspService.instance.diagnostics.listen((fileDiag) {
      print('[LSP DEBUG] Stream listener fired: filePath=${fileDiag.filePath} count=${fileDiag.diagnostics.length}');
      if (!mounted) return;
      final currentErrors = ref.read(editorProvider).lspErrors;
      final updatedErrors = currentErrors.where((e) => e.filePath != fileDiag.filePath).toList()
        ..addAll(fileDiag.diagnostics);
      print('[LSP DEBUG] setLspErrors with ${updatedErrors.length} total errors');
      ref.read(editorProvider.notifier).setLspErrors(updatedErrors);
    });
  }

  @override
  void dispose() {
    _diagnosticsSubscription?.cancel();
    _startupController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rootPath = ref.watch(projectProvider.select((s) => s.rootPath));
    final hasProject = rootPath != null;
    final uiState = ref.watch(uiProvider);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): _onSave,
        const SingleActivator(LogicalKeyboardKey.keyW, meta: true): _onCloseTab,
        const SingleActivator(LogicalKeyboardKey.keyI, meta: true): _toggleChat,
        const SingleActivator(LogicalKeyboardKey.keyB, meta: true): _toggleBrowser,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: const Color(0xFF120D0A),
          body: Stack(
            children: [
              // Startup Wave Animation
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _waveAnimation,
                  builder: (context, child) {
                    return CustomPaint(
                      painter: _StartupWavePainter(progress: _waveAnimation.value),
                    );
                  },
                ),
              ),
              Column(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        if (!hasProject)
                          const Expanded(child: FileTree())
                        else ...[
                          const _SidePanel(),
                          const VerticalDivider(width: 1, color: Color(0xFF1E140D)),
                          Expanded(
                            child: Column(
                              children: [
                                const EditorTabs(),
                                const Divider(height: 1, color: Color(0xFF1E140D)),
                                const Expanded(child: CodeEditor()),
                              ],
                            ),
                          ),
                        ],
                        if (uiState.isChatVisible && hasProject) ...[
                          const VerticalDivider(width: 1, color: Color(0xFF1E140D)),
                          const ChatPanel(),
                        ],
                        if (uiState.isBrowserVisible && hasProject) ...[
                          const VerticalDivider(width: 1, color: Color(0xFF1E140D)),
                          const BrowserPanel(),
                        ],
                      ],
                    ),
                  ),
                  if (hasProject)
                    StatusBar(
                      onToggleChat: _toggleChat,
                      isChatVisible: uiState.isChatVisible,
                      onToggleBrowser: _toggleBrowser,
                      isBrowserVisible: uiState.isBrowserVisible,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _onSave() async {
    final tab = ref.read(editorProvider).activeTab;
    if (tab == null) return;

    final ok = await ref.read(projectProvider.notifier).writeFile(tab.filePath, tab.content);
    if (ok) {
      ref.read(editorProvider.notifier).markClean(tab.id);
    }
  }

  void _onCloseTab() {
    final editorState = ref.read(editorProvider);
    if (editorState.activeTabId != null) {
      ref.read(editorProvider.notifier).closeTab(editorState.activeTabId!);
    }
  }

  void _toggleChat() {
    ref.read(uiProvider.notifier).toggleChat();
  }

  void _toggleBrowser() {
    ref.read(uiProvider.notifier).toggleBrowser();
  }
}

class _StartupWavePainter extends CustomPainter {
  final double progress;

  _StartupWavePainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= -0.5 || progress >= 1.5) return;

    // Convert progress (1.5 to -0.5) to a normalized 0.0 to 1.0
    final tGlobal = ((1.5 - progress) / 2.0).clamp(0.0, 1.0);
    
    const layers = 25;
    final paint = Paint()..style = PaintingStyle.fill;

    for (int i = 0; i < layers; i++) {
      // Staggered timing for organic feel
      final t = (tGlobal * 1.5 - i * 0.02).clamp(0.0, 1.0);
      if (t <= 0 || t >= 1.0) continue;

      // Pulse opacity based on progress
      final fade = math.pow(math.sin(t * math.pi), 0.7).toDouble();
      // Deeper, darker brown-orange for a "shadowy" glow
      paint.color = const Color(0xFF5C3011).withOpacity(0.6 * fade);
      
      // Dramatic blur
      final sigma = (180.0 + i * 100.0) * (1.0 + t * 2.5);
      paint.maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);

      // Mega wide, uneven ellipses
      final w = size.width * 6.0;
      final h = size.height * 0.5 * (1.0 + t * 4.0) * (0.5 + math.sin(i * 1.5).abs());
      
      // Sweep from bottom to top (following the progress)
      final yPos = size.height * (1.6 - t * 2.2) + math.cos(i * 1.1) * 300.0;
      final xPos = size.width / 2 + math.sin(i * 0.8 + t * 5.0) * 400.0;

      canvas.drawOval(
        Rect.fromCenter(center: Offset(xPos, yPos), width: w, height: h),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StartupWavePainter oldDelegate) => oldDelegate.progress != progress;
}

class _SidePanel extends ConsumerWidget {
  const _SidePanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rootPath = ref.watch(projectProvider.select((s) => s.rootPath));
    final hasProject = rootPath != null;
    final uiState = ref.watch(uiProvider);
    final screenWidth = MediaQuery.of(context).size.width;

    final resolved = uiState.resolveWidths(screenWidth);

    return Container(
      width: resolved.sidePanelWidth,
      color: const Color(0xFF0F0B09),
      child: Stack(
        children: [
          // Main layout content
          Positioned.fill(
            child: Column(
              children: [
                if (hasProject) ...[
                  const FileSearchBar(),
                  const Divider(height: 1, color: Color(0xFF1E140D)),
                ],
                const Expanded(child: FileTree()),
              ],
            ),
          ),
          // Drag handle for resizing panel width (right border of side panel)
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: 8,
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeLeftRight,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragUpdate: (details) {
                  ref.read(uiProvider.notifier).updateSidePanelWidth(details.delta.dx, screenWidth);
                },
                child: Container(
                  width: 8,
                  decoration: const BoxDecoration(
                    color: Colors.transparent,
                    border: Border(
                      right: BorderSide(color: Color(0xFF1E140D), width: 1.5),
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
}
