import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/browser_entry.dart';
import '../models/chat_message.dart';

class BrowserState {
  final String url;
  final bool isLoading;
  final bool canGoBack;
  final bool canGoForward;
  final List<ConsoleLog> logs;
  final List<NetworkRequest> networkRequests;
  final InspectorTab activeInspectorTab;
  final String selectedHtml;
  final bool isInspectMode;

  const BrowserState({
    this.url = '',
    this.isLoading = false,
    this.canGoBack = false,
    this.canGoForward = false,
    this.logs = const [],
    this.networkRequests = const [],
    this.activeInspectorTab = InspectorTab.logs,
    this.selectedHtml = '',
    this.isInspectMode = false,
  });

  BrowserState copyWith({
    String? url,
    bool? isLoading,
    bool? canGoBack,
    bool? canGoForward,
    List<ConsoleLog>? logs,
    List<NetworkRequest>? networkRequests,
    InspectorTab? activeInspectorTab,
    String? selectedHtml,
    bool? isInspectMode,
  }) {
    return BrowserState(
      url: url ?? this.url,
      isLoading: isLoading ?? this.isLoading,
      canGoBack: canGoBack ?? this.canGoBack,
      canGoForward: canGoForward ?? this.canGoForward,
      logs: logs ?? this.logs,
      networkRequests: networkRequests ?? this.networkRequests,
      activeInspectorTab: activeInspectorTab ?? this.activeInspectorTab,
      selectedHtml: selectedHtml ?? this.selectedHtml,
      isInspectMode: isInspectMode ?? this.isInspectMode,
    );
  }
}

class BrowserNotifier extends Notifier<BrowserState> {
  int _counter = 0;

  @override
  BrowserState build() => const BrowserState();

  void setUrl(String url) {
    state = state.copyWith(url: url);
  }

  void setLoading(bool loading) {
    state = state.copyWith(isLoading: loading);
  }

  void setNavigation(bool canGoBack, bool canGoForward) {
    state = state.copyWith(
      canGoBack: canGoBack,
      canGoForward: canGoForward,
    );
  }

  void addLog(String level, String message) {
    final log = ConsoleLog(
      id: _nextId(),
      level: level,
      message: message,
      timestamp: DateTime.now(),
    );
    state = state.copyWith(logs: [...state.logs, log]);
  }

  void addNetworkRequest(String id, String method, String url) {
    final req = NetworkRequest(
      id: id,
      method: method,
      url: url,
      timestamp: DateTime.now(),
    );
    state = state.copyWith(
      networkRequests: [...state.networkRequests, req],
    );
  }

  void updateNetworkRequest(String id, int statusCode, int durationMs) {
    final updated = state.networkRequests.map((r) {
      if (r.id == id) {
        return NetworkRequest(
          id: r.id,
          method: r.method,
          url: r.url,
          statusCode: statusCode,
          durationMs: durationMs,
          timestamp: r.timestamp,
        );
      }
      return r;
    }).toList();
    state = state.copyWith(networkRequests: updated);
  }

  void setInspectorTab(InspectorTab tab) {
    state = state.copyWith(activeInspectorTab: tab);
  }

  void setSelectedHtml(String html) {
    state = state.copyWith(selectedHtml: html);
  }

  void setInspectMode(bool active) {
    state = state.copyWith(isInspectMode: active);
  }

  void clearLogs() {
    state = state.copyWith(logs: [], networkRequests: []);
  }

  ContextFile logToContextFile(dynamic entry) {
    final content = entry is ConsoleLog
        ? entry.formatted
        : (entry as NetworkRequest).formatted;
    final label = entry is ConsoleLog ? 'console.log' : 'network';
    return ContextFile(
      path: 'browser:$label',
      content: content,
      label: label,
    );
  }

  ContextFile selectedHtmlToContextFile() {
    return ContextFile(
      path: 'browser:html_element',
      content: state.selectedHtml,
      label: 'html_element.html',
    );
  }

  String _nextId() {
    _counter++;
    return 'br_${DateTime.now().millisecondsSinceEpoch}_$_counter';
  }
}

final browserProvider = NotifierProvider<BrowserNotifier, BrowserState>(
  BrowserNotifier.new,
);
