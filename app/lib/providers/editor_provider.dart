import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/editor_tab.dart';
import '../services/lsp_service.dart';

class EditorState {
  final List<EditorTab> tabs;
  final String? activeTabId;
  final int cursorLine;
  final int cursorColumn;
  final List<LspDiagnostic> lspErrors;
  final int fileVersion;

  const EditorState({
    this.tabs = const [],
    this.activeTabId,
    this.cursorLine = 1,
    this.cursorColumn = 1,
    this.lspErrors = const [],
    this.fileVersion = 0,
  });

  EditorState copyWith({
    List<EditorTab>? tabs,
    String? activeTabId,
    int? cursorLine,
    int? cursorColumn,
    List<LspDiagnostic>? lspErrors,
    int? fileVersion,
  }) {
    return EditorState(
      tabs: tabs ?? this.tabs,
      activeTabId: activeTabId ?? this.activeTabId,
      cursorLine: cursorLine ?? this.cursorLine,
      cursorColumn: cursorColumn ?? this.cursorColumn,
      lspErrors: lspErrors ?? this.lspErrors,
      fileVersion: fileVersion ?? this.fileVersion,
    );
  }

  EditorTab? get activeTab {
    if (activeTabId == null) return null;
    try {
      return tabs.firstWhere((t) => t.id == activeTabId);
    } catch (_) {
      return null;
    }
  }
}

class EditorNotifier extends Notifier<EditorState> {
  @override
  EditorState build() => const EditorState();

  void openFile(String filePath, String fileName, String content) {
    final id = filePath;
    final existingIndex = state.tabs.indexWhere((t) => t.id == id);

    if (existingIndex >= 0) {
      state = state.copyWith(activeTabId: id);
      return;
    }

    final newTab = EditorTab(id: id, filePath: filePath, fileName: fileName, content: content);
    state = state.copyWith(
      tabs: [...state.tabs, newTab],
      activeTabId: id,
    );

    LspService.instance.openFile(filePath, content: content);
  }

  void closeTab(String tabId) {
    LspService.instance.closeFile(tabId);

    final newTabs = state.tabs.where((t) => t.id != tabId).toList();
    String? newActive;
    if (state.activeTabId == tabId) {
      newActive = newTabs.isNotEmpty ? newTabs.last.id : null;
    } else {
      newActive = state.activeTabId;
    }
    final updatedErrors = state.lspErrors.where((e) => e.filePath != tabId).toList();
    state = state.copyWith(tabs: newTabs, activeTabId: newActive, lspErrors: updatedErrors);
  }

  void setActiveTab(String tabId) {
    state = state.copyWith(activeTabId: tabId);
  }

  void updateContent(String tabId, String content) {
    final version = state.fileVersion + 1;
    final newTabs = state.tabs.map((t) {
      if (t.id == tabId) return t.copyWith(content: content, isDirty: true);
      return t;
    }).toList();
    state = state.copyWith(tabs: newTabs, fileVersion: version);

    LspService.instance.updateFile(tabId, content, version);
  }

  void markClean(String tabId) {
    final newTabs = state.tabs.map((t) {
      if (t.id == tabId) return t.copyWith(isDirty: false);
      return t;
    }).toList();
    state = state.copyWith(tabs: newTabs);
  }

  void setCursorPosition(int line, int column) {
    state = state.copyWith(cursorLine: line, cursorColumn: column);
  }

  void setLspErrors(List<LspDiagnostic> errors) {
    state = state.copyWith(lspErrors: errors);
  }
}

final editorProvider = NotifierProvider<EditorNotifier, EditorState>(
  EditorNotifier.new,
);
