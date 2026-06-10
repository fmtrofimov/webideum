import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import '../../models/file_node.dart';
import '../../models/project_config.dart';
import '../../providers/project_provider.dart';
import '../../providers/editor_provider.dart';
import '../common/sync_dialog.dart';

const _indentWidth = 16.0;
const _lineColor = Color(0xFF5C4033); // Strong ember line

class FileTree extends ConsumerStatefulWidget {
  const FileTree({super.key});

  @override
  ConsumerState<FileTree> createState() => _FileTreeState();
}

class _FileTreeState extends ConsumerState<FileTree> {
  Offset _mousePosition = Offset.zero;
  bool _shiftPressed = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    super.dispose();
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (!mounted) return false;
    final isShift = event.logicalKey == LogicalKeyboardKey.shiftLeft || 
                    event.logicalKey == LogicalKeyboardKey.shiftRight;

    if (event is KeyDownEvent) {
      if (isShift && !_shiftPressed) {
        final state = ref.read(projectProvider);
        final hoveredPath = state.hoveredPath;
        if (hoveredPath != null) {
          _shiftPressed = true;
          // Find the node to open the context menu
          try {
            final node = state.flatNodes.firstWhere((n) => n.path == hoveredPath);
            _showContextMenu(context, ref, node, _mousePosition);
            return true;
          } catch (_) {}
        }
      }
    } else if (event is KeyUpEvent) {
      if (isShift) {
        _shiftPressed = false;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(projectProvider);

    if (state.rootPath == null) {
      return _buildEmptyState(context, ref);
    }

    return Listener(
      onPointerHover: (event) => _mousePosition = event.position,
      onPointerMove: (event) => _mousePosition = event.position,
      onPointerDown: (event) => _mousePosition = event.position,
      child: Column(
        children: [
          _buildHeader(context, ref, state),
          Expanded(
            child: ListView.builder(
              itemCount: state.flatNodes.length,
              itemBuilder: (context, index) {
                final file = state.flatNodes[index];
                return _TreeLine(
                  file: file,
                  isExpanded: state.searchQuery.isNotEmpty || state.expandedPaths.contains(file.path),
                  isActive: file.path == ref.watch(editorProvider).activeTabId,
                  hasMore: state.getHasMore(file.path),
                  isLast: false, 
                  ref: ref,
                  onExpand: file.isDirectory
                      ? () => ref.read(projectProvider.notifier).toggleDir(file.path)
                      : null,
                  onOpen: !file.isDirectory
                      ? () => _openFile(context, ref, file)
                      : null,
                  onContextMenu: (pos) => _showContextMenu(context, ref, file, pos),
                  isRenaming: state.renamingPath == file.path,
                  renameController: state.renamingPath == file.path ? state.renameController : null,
                  onRenameConfirm: () => ref.read(projectProvider.notifier).confirmRename(),
                  onRenameCancel: () => ref.read(projectProvider.notifier).cancelRename(),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, WidgetRef ref, ProjectState state) {
    final projectName = state.rootPath?.split('/').last.toUpperCase() ?? 'EXPLORER';
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFF1E140D))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              projectName,
              style: const TextStyle(
                color: Color(0xFF969696),
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.0,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          _ToolbarButton(
            icon: Icons.refresh,
            tooltip: 'Refresh',
            onPressed: () => ref.read(projectProvider.notifier).refreshFiles(),
          ),
          _ToolbarButton(
            icon: Icons.close_rounded,
            tooltip: 'Close Project',
            color: const Color(0xFF5C4033),
            onPressed: () => ref.read(projectProvider.notifier).disconnect(),
          ),
        ],
      ),
    );
  }

  void _openFile(BuildContext context, WidgetRef ref, FileNode file) async {
    final content = await ref.read(projectProvider.notifier).readFile(file.path);
    ref.read(editorProvider.notifier).openFile(file.path, file.name, content);
  }

  void _showContextMenu(BuildContext context, WidgetRef ref, FileNode file, Offset pos) {
    _showGlassContextMenu(context, pos, [
      _SshMenuItem(
        icon: Icons.edit_outlined,
        label: 'RENAME',
        onTap: () {
          ref.read(projectProvider.notifier).startRename(file.path, file.name);
        },
      ),
      _SshMenuItem(
        icon: Icons.delete_outline_rounded,
        label: 'DELETE',
        iconColor: const Color(0xFFF44336),
        onTap: () {
          ref.read(projectProvider.notifier).deleteNode(file.path);
        },
      ),
    ]);
  }

  Widget _buildEmptyState(BuildContext context, WidgetRef ref) {
    return Container(
      width: double.infinity,
      height: double.infinity,
      color: Colors.transparent,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/logo.png',
              width: 240,
              height: 240,
              fit: BoxFit.contain,
            ),
            const SizedBox(height: 48),
            _PremiumButton(
              onPressed: () => _openLocalFolder(context, ref),
              icon: Icons.folder_open_rounded,
              label: 'OPEN PROJECT',
              isPrimary: true,
            ),
            const SizedBox(height: 16),
            _PremiumButton(
              onPressed: () => _showConnectDialog(context, ref),
              icon: Icons.hub_outlined,
              label: 'CONNECT REMOTE',
              isPrimary: false,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openLocalFolder(BuildContext context, WidgetRef ref) async {
    try {
      final dir = await _pickDirectory(context);
      if (dir != null) {
        await ref.read(projectProvider.notifier).openLocalFolder(dir.path);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to open folder: $e')),
        );
      }
    }
  }

  Future<Directory?> _pickDirectory(BuildContext context) async {
    try {
      await FilePicker.skipEntitlementsChecks();
    } catch (_) {}
    final path = await FilePicker.getDirectoryPath(
      dialogTitle: 'Select Project Folder',
    );
    if (path != null) return Directory(path);
    return null;
  }

  void _showConnectDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => _SshManagerDialog(ref: ref),
    );
  }
}

class _ToolbarButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color? color;

  const _ToolbarButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onPressed,
        child: Tooltip(
          message: tooltip,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Icon(icon, size: 14, color: color ?? const Color(0xFF969696)),
          ),
        ),
      ),
    );
  }
}

void _showGlassContextMenu(BuildContext context, Offset position, List<_SshMenuItem> items) {
  OverlayEntry? entry;
  final hoveredItem = ValueNotifier<_SshMenuItem?>(null);
  
  bool handleGlobalKeyEvent(KeyEvent event) {
    if (event is KeyUpEvent && (event.logicalKey == LogicalKeyboardKey.shiftLeft || event.logicalKey == LogicalKeyboardKey.shiftRight)) {
      HardwareKeyboard.instance.removeHandler(handleGlobalKeyEvent);
      if (hoveredItem.value != null) {
        hoveredItem.value!.onTap();
      }
      entry?.remove();
      return true;
    }
    return false;
  }

  HardwareKeyboard.instance.addHandler(handleGlobalKeyEvent);

  entry = OverlayEntry(
    builder: (context) => Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: () {
              HardwareKeyboard.instance.removeHandler(handleGlobalKeyEvent);
              entry?.remove();
            },
            onSecondaryTap: () {
              HardwareKeyboard.instance.removeHandler(handleGlobalKeyEvent);
              entry?.remove();
            },
            behavior: HitTestBehavior.opaque,
            child: Container(color: Colors.transparent),
          ),
        ),
        Positioned(
          left: position.dx == 0 ? MediaQuery.of(context).size.width / 2 - 100 : position.dx,
          top: position.dy == 0 ? MediaQuery.of(context).size.height / 2 - 50 : position.dy,
          child: Material(
            color: Colors.transparent,
            child: Container(
              width: 200,
              decoration: BoxDecoration(
                color: const Color(0xFF0F0B09).withValues(alpha: 0.95),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF1E140D), width: 1),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.4),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: items.map((item) => _MenuActionWrapper(
                  item: item,
                  onHoverChanged: (isHovered) {
                    if (isHovered) hoveredItem.value = item;
                    else if (hoveredItem.value == item) hoveredItem.value = null;
                  },
                  onTap: () {
                    HardwareKeyboard.instance.removeHandler(handleGlobalKeyEvent);
                    entry?.remove();
                    item.onTap();
                  },
                )).toList(),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Overlay.of(context).insert(entry);
}

class _MenuActionWrapper extends StatefulWidget {
  final _SshMenuItem item;
  final VoidCallback onTap;
  final ValueChanged<bool> onHoverChanged;
  const _MenuActionWrapper({required this.item, required this.onTap, required this.onHoverChanged});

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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: _hovered ? const Color(0xFF1E140D) : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              Icon(widget.item.icon, size: 16, color: widget.item.iconColor ?? const Color(0xFF969696)),
              const SizedBox(width: 12),
              Text(
                widget.item.label,
                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.0),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SshMenuItem {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? iconColor;
  _SshMenuItem({required this.icon, required this.label, required this.onTap, this.iconColor});
}

class _SshManagerDialog extends StatefulWidget {
  final WidgetRef ref;
  const _SshManagerDialog({required this.ref});

  @override
  State<_SshManagerDialog> createState() => _SshManagerDialogState();
}

class _SshManagerDialogState extends State<_SshManagerDialog> {
  bool _isAdding = false;
  bool _rememberSsh = true;
  
  final hostController = TextEditingController();
  final userController = TextEditingController();
  final pathController = TextEditingController(text: '/');
  final passwordController = TextEditingController();

  final List<Map<String, String>> _servers = [
    {'name': 'Production API', 'host': 'api.webideum.com', 'user': 'root'},
    {'name': 'Staging Server', 'host': '192.168.1.50', 'user': 'fedor'},
  ];

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF0F0B09),
      contentPadding: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFF1E140D), width: 1),
      ),
      content: Container(
        width: 400,
        height: 480,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0xFF1E140D))),
              ),
              child: Row(
                children: [
                  Text(
                    _isAdding ? 'ADD REMOTE SERVER' : 'REMOTE ACCESS',
                    style: const TextStyle(
                      color: Colors.white, 
                      fontSize: 12, 
                      fontWeight: FontWeight.w200, 
                      letterSpacing: 2.0
                    ),
                  ),
                  const Spacer(),
                  if (!_isAdding)
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: () => setState(() => _isAdding = true),
                        child: const Row(
                          children: [
                            Icon(Icons.add, size: 14, color: Color(0xFFE67E22)),
                            SizedBox(width: 4),
                            Text('ADD SERVER', style: TextStyle(color: Color(0xFFE67E22), fontSize: 10, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: _isAdding ? _buildAddForm() : _buildServerList(),
            ),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0xFF1E140D))),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Expanded(
                    child: _PremiumButton(
                      onPressed: () {
                        if (_isAdding) {
                          setState(() => _isAdding = false);
                        } else {
                          Navigator.pop(context);
                        }
                      },
                      label: 'CANCEL',
                      isPrimary: false,
                      small: true,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _PremiumButton(
                      onPressed: _isAdding ? _onConnect : () {},
                      label: _isAdding ? 'CONNECT' : 'SELECT SERVER',
                      isPrimary: true,
                      small: true,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildServerList() {
    return ListView.builder(
      itemCount: _servers.length,
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemBuilder: (context, index) {
        final server = _servers[index];
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: InkWell(
            onTap: () => _onConnectWithConfig(server['host']!, server['user']!),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                children: [
                  const Icon(Icons.dns_outlined, size: 20, color: Color(0xFF5C4033)),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          server['name']!,
                          style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          '${server['user']}@${server['host']}',
                          style: const TextStyle(color: Color(0xFF5A5A5A), fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFF332219)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildAddForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          _buildTextField(hostController, 'HOST'),
          _buildTextField(userController, 'USERNAME'),
          _buildTextField(passwordController, 'CREDENTIALS', obscure: true),
          _buildTextField(pathController, 'PATH'),
          const SizedBox(height: 8),
          Row(
            children: [
              SizedBox(
                width: 20, height: 20,
                child: Checkbox(
                  value: _rememberSsh,
                  onChanged: (v) => setState(() => _rememberSsh = v ?? false),
                  activeColor: const Color(0xFFE67E22),
                  checkColor: Colors.black,
                  side: const BorderSide(color: Color(0xFF1E140D)),
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'REMEMBER SSH CONFIGURATION',
                style: TextStyle(color: Color(0xFF5A5A5A), fontSize: 10, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTextField(TextEditingController controller, String label, {bool obscure = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: TextField(
        controller: controller,
        obscureText: obscure,
        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w300),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: Color(0xFF5C4033), fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1.0),
          enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFF1E140D))),
          focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFE67E22))),
          contentPadding: const EdgeInsets.symmetric(vertical: 4),
        ),
      ),
    );
  }

  void _onConnect() async {
    final config = ProjectConfig(
      host: hostController.text,
      user: userController.text,
      credentials: passwordController.text.isNotEmpty ? passwordController.text : null,
      authType: passwordController.text.isNotEmpty ? 0 : 2,
      remotePath: pathController.text,
    );
    await widget.ref.read(projectProvider.notifier).connectSsh(config);
    if (mounted) {
      Navigator.pop(context);
      if (widget.ref.read(projectProvider).mode == ProjectMode.ssh) {
        showSyncDialog(context, widget.ref);
      }
    }
  }

  void _onConnectWithConfig(String host, String user) async {
    final config = ProjectConfig(
      host: host,
      user: user,
      remotePath: '/',
    );
    await widget.ref.read(projectProvider.notifier).connectSsh(config);
    if (mounted) {
      Navigator.pop(context);
      if (widget.ref.read(projectProvider).mode == ProjectMode.ssh) {
        showSyncDialog(context, widget.ref);
      }
    }
  }
}

class _PremiumButton extends StatefulWidget {
  final VoidCallback onPressed;
  final IconData? icon;
  final String label;
  final bool isPrimary;
  final bool small;

  const _PremiumButton({
    required this.onPressed,
    this.icon,
    required this.label,
    required this.isPrimary,
    this.small = false,
  });

  @override
  State<_PremiumButton> createState() => _PremiumButtonState();
}

class _PremiumButtonState extends State<_PremiumButton> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accentColor = const Color(0xFFE67E22);
    final deepAccent = const Color(0xFF9E5616);
    final secondaryColor = const Color(0xFF130D0A);
    
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          width: widget.small ? double.infinity : 240,
          height: widget.small ? 36 : 48,
          decoration: BoxDecoration(
            color: widget.isPrimary 
                ? (_hovered ? deepAccent : accentColor)
                : secondaryColor,
            borderRadius: BorderRadius.circular(widget.small ? 8 : 12),
            boxShadow: [
              if (!widget.isPrimary && _hovered)
                BoxShadow(
                  color: accentColor.withValues(alpha: 0.15),
                  blurRadius: 20,
                  spreadRadius: 1,
                ),
            ],
          ),
          child: Stack(
            children: [
              if (!widget.isPrimary)
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, child) {
                      return CustomPaint(
                        painter: _ShimmerBorderPainter(
                          progress: _controller.value,
                          color: _hovered ? Colors.white : accentColor,
                          borderRadius: widget.small ? 8 : 12,
                          opacity: _hovered ? 1.0 : 0.45,
                        ),
                      );
                    },
                  ),
                ),
              if (widget.isPrimary)
                 Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(widget.small ? 8 : 12),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.1), width: 0.5),
                    ),
                  ),
                ),
              Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.icon != null) ...[
                      Icon(
                        widget.icon,
                        size: widget.small ? 14 : 18,
                        color: widget.isPrimary ? Colors.white : (_hovered ? Colors.white : accentColor),
                      ),
                      SizedBox(width: widget.small ? 8 : 12),
                    ],
                    Text(
                      widget.label,
                      style: TextStyle(
                        color: widget.isPrimary ? Colors.white : (_hovered ? Colors.white : accentColor.withValues(alpha: 0.8)),
                        fontSize: widget.small ? 11 : 13,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShimmerBorderPainter extends CustomPainter {
  final double progress;
  final Color color;
  final double borderRadius;
  final double opacity;

  _ShimmerBorderPainter({
    required this.progress, 
    required this.color, 
    required this.borderRadius,
    this.opacity = 1.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(borderRadius));
    
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    final gradient = SweepGradient(
      colors: [
        color.withValues(alpha: 0.1 * opacity),
        color,
        color.withValues(alpha: 0.1 * opacity),
      ],
      stops: const [0.0, 0.5, 1.0],
      transform: GradientRotation(progress * 2 * 3.14159),
    );

    paint.shader = gradient.createShader(rect);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _ShimmerBorderPainter oldDelegate) => 
    oldDelegate.progress != progress || oldDelegate.color != color || oldDelegate.opacity != opacity;
}

class _TreeLine extends StatefulWidget {
  final FileNode file;
  final bool isExpanded;
  final bool isActive;
  final List<bool> hasMore;
  final bool isLast;
  final WidgetRef ref;
  final VoidCallback? onExpand;
  final VoidCallback? onOpen;
  final void Function(Offset pos)? onContextMenu;
  final bool isRenaming;
  final TextEditingController? renameController;
  final VoidCallback? onRenameConfirm;
  final VoidCallback? onRenameCancel;

  const _TreeLine({
    required this.file,
    required this.isExpanded,
    required this.isActive,
    required this.hasMore,
    required this.isLast,
    required this.ref,
    this.onExpand,
    this.onOpen,
    this.onContextMenu,
    this.isRenaming = false,
    this.renameController,
    this.onRenameConfirm,
    this.onRenameCancel,
  });

  @override
  _TreeLineState createState() => _TreeLineState();
}

class _TreeLineState extends State<_TreeLine> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isDir = widget.file.isDirectory;
    final bgColor = widget.isActive
            ? const Color(0xFF2D1E14) // Slightly lighter brown for active
            : _hovered
                ? const Color(0xFF1A120B)
                : Colors.transparent;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        setState(() => _hovered = true);
        widget.ref.read(projectProvider.notifier).setHoveredPath(widget.file.path);
      },
      onExit: (_) {
        setState(() => _hovered = false);
        widget.ref.read(projectProvider.notifier).setHoveredPath(null);
      },
      child: GestureDetector(
        onSecondaryTapUp: (details) {
          widget.onContextMenu?.call(details.globalPosition);
        },
        onTap: () {
          if (widget.onExpand != null) widget.onExpand!();
          if (widget.onOpen != null) widget.onOpen!();
        },
        child: Container(
          color: bgColor,
          height: 32, // Consistent height for monolithic lines
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ..._buildIndent(),
              const SizedBox(width: 8),
              Icon(
                isDir 
                  ? (widget.isExpanded ? Icons.keyboard_arrow_down_rounded : Icons.keyboard_arrow_right_rounded)
                  : Icons.description_outlined,
                size: 16,
                color: isDir ? const Color(0xFFE67E22) : (widget.isActive ? const Color(0xFFE67E22) : const Color(0xFF5C4033)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: widget.isRenaming 
                  ? _buildRenameField() 
                  : Container(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        widget.file.name,
                        style: TextStyle(
                          color: _hovered || widget.isActive ? Colors.white : const Color(0xFF969696),
                          fontSize: 13,
                          fontWeight: widget.isActive ? FontWeight.bold : FontWeight.normal,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
              ),
              if (widget.isActive)
                Container(
                  width: 2,
                  height: 32,
                  color: const Color(0xFFE67E22),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRenameField() {
    return Container(
      height: 32,
      alignment: Alignment.centerLeft,
      child: TextField(
        controller: widget.renameController,
        autofocus: true,
        style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.0),
        cursorColor: const Color(0xFFE67E22),
        decoration: const InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.zero,
          border: InputBorder.none,
        ),
        onSubmitted: (_) => widget.onRenameConfirm?.call(),
        onTapOutside: (_) => widget.onRenameCancel?.call(),
      ),
    );
  }

  List<Widget> _buildIndent() {
    final widgets = <Widget>[];
    for (int i = 0; i < widget.hasMore.length; i++) {
      widgets.add(
        SizedBox(
          width: _indentWidth,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 7,
                top: -2, // Overlap to ensure zero gaps
                bottom: -2,
                child: Container(
                  width: 1.5,
                  color: _lineColor,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return widgets;
  }
}
