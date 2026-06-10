import 'package:flutter_riverpod/flutter_riverpod.dart';

class ResolvedWidths {
  final double sidePanelWidth;
  final double chatWidth;
  final double browserWidth;

  const ResolvedWidths({
    required this.sidePanelWidth,
    required this.chatWidth,
    required this.browserWidth,
  });
}

class UiState {
  final bool isChatVisible;
  final bool isBrowserVisible;
  final double sidePanelWidth;
  final double chatWidth;
  final double browserWidth;

  const UiState({
    this.isChatVisible = false,
    this.isBrowserVisible = false,
    this.sidePanelWidth = 260.0,
    this.chatWidth = 320.0,
    this.browserWidth = 450.0,
  });

  UiState copyWith({
    bool? isChatVisible,
    bool? isBrowserVisible,
    double? sidePanelWidth,
    double? chatWidth,
    double? browserWidth,
  }) {
    return UiState(
      isChatVisible: isChatVisible ?? this.isChatVisible,
      isBrowserVisible: isBrowserVisible ?? this.isBrowserVisible,
      sidePanelWidth: sidePanelWidth ?? this.sidePanelWidth,
      chatWidth: chatWidth ?? this.chatWidth,
      browserWidth: browserWidth ?? this.browserWidth,
    );
  }

  ResolvedWidths resolveWidths(double screenWidth) {
    const minEditorWidth = 260.0;
    const minSide = 150.0;
    const minChat = 200.0;
    const minBrowser = 250.0;

    double dividersWidth = 1.0; // sidePanel divider
    if (isChatVisible) dividersWidth += 1.0;
    if (isBrowserVisible) dividersWidth += 1.0;

    final maxPanelsWidth = screenWidth - minEditorWidth - dividersWidth;
    
    if (maxPanelsWidth <= 0) {
      return const ResolvedWidths(
        sidePanelWidth: 0.0,
        chatWidth: 0.0,
        browserWidth: 0.0,
      );
    }

    double targetSide = sidePanelWidth.clamp(minSide, double.infinity);
    double targetChat = isChatVisible ? chatWidth.clamp(minChat, double.infinity) : 0.0;
    double targetBrowser = isBrowserVisible ? browserWidth.clamp(minBrowser, double.infinity) : 0.0;

    double totalTarget = targetSide + targetChat + targetBrowser;

    if (totalTarget <= maxPanelsWidth) {
      return ResolvedWidths(
        sidePanelWidth: targetSide,
        chatWidth: targetChat,
        browserWidth: targetBrowser,
      );
    }

    double minSideEffective = minSide;
    double minChatEffective = isChatVisible ? minChat : 0.0;
    double minBrowserEffective = isBrowserVisible ? minBrowser : 0.0;
    double totalMin = minSideEffective + minChatEffective + minBrowserEffective;

    if (totalMin <= maxPanelsWidth) {
      final sumDiff = (targetSide - minSideEffective) + 
                      (targetChat - minChatEffective) + 
                      (targetBrowser - minBrowserEffective);
      final factor = sumDiff > 0 ? (maxPanelsWidth - totalMin) / sumDiff : 0.0;

      return ResolvedWidths(
        sidePanelWidth: minSideEffective + (targetSide - minSideEffective) * factor,
        chatWidth: minChatEffective + (targetChat - minChatEffective) * factor,
        browserWidth: minBrowserEffective + (targetBrowser - minBrowserEffective) * factor,
      );
    } else {
      final factor = maxPanelsWidth / totalMin;
      return ResolvedWidths(
        sidePanelWidth: minSideEffective * factor,
        chatWidth: minChatEffective * factor,
        browserWidth: minBrowserEffective * factor,
      );
    }
  }
}

class UiNotifier extends Notifier<UiState> {
  @override
  UiState build() => const UiState();

  void toggleChat() {
    state = state.copyWith(isChatVisible: !state.isChatVisible);
  }

  void setChatVisible(bool visible) {
    state = state.copyWith(isChatVisible: visible);
  }

  void toggleBrowser() {
    state = state.copyWith(isBrowserVisible: !state.isBrowserVisible);
  }

  void setBrowserVisible(bool visible) {
    state = state.copyWith(isBrowserVisible: visible);
  }

  void updateSidePanelWidth(double delta, double screenWidth) {
    final resolved = state.resolveWidths(screenWidth);
    
    const minEditorWidth = 260.0;
    double dividersWidth = 1.0;
    if (state.isChatVisible) dividersWidth += 1.0;
    if (state.isBrowserVisible) dividersWidth += 1.0;

    double otherPanelsWidth = 0.0;
    if (state.isChatVisible) otherPanelsWidth += resolved.chatWidth;
    if (state.isBrowserVisible) otherPanelsWidth += resolved.browserWidth;

    final maxAllowed = (screenWidth - minEditorWidth - dividersWidth - otherPanelsWidth).clamp(150.0, double.infinity);
    final newSideWidth = (resolved.sidePanelWidth + delta).clamp(150.0, maxAllowed);

    state = state.copyWith(
      sidePanelWidth: newSideWidth,
    );
  }

  void updateChatWidth(double delta, double screenWidth) {
    final resolved = state.resolveWidths(screenWidth);
    
    const minEditorWidth = 260.0;
    double dividersWidth = 1.0;
    if (state.isChatVisible) dividersWidth += 1.0;
    if (state.isBrowserVisible) dividersWidth += 1.0;

    double otherPanelsWidth = resolved.sidePanelWidth;
    if (state.isBrowserVisible) otherPanelsWidth += resolved.browserWidth;

    final maxAllowed = (screenWidth - minEditorWidth - dividersWidth - otherPanelsWidth).clamp(200.0, double.infinity);
    final newChatWidth = (resolved.chatWidth - delta).clamp(200.0, maxAllowed);

    state = state.copyWith(
      chatWidth: newChatWidth,
    );
  }

  void updateBrowserWidth(double delta, double screenWidth) {
    final resolved = state.resolveWidths(screenWidth);
    
    const minEditorWidth = 260.0;
    double dividersWidth = 1.0;
    if (state.isChatVisible) dividersWidth += 1.0;
    if (state.isBrowserVisible) dividersWidth += 1.0;

    double otherPanelsWidth = resolved.sidePanelWidth;
    if (state.isChatVisible) otherPanelsWidth += resolved.chatWidth;

    final maxAllowed = (screenWidth - minEditorWidth - dividersWidth - otherPanelsWidth).clamp(250.0, double.infinity);
    final newBrowserWidth = (resolved.browserWidth - delta).clamp(250.0, maxAllowed);

    state = state.copyWith(
      browserWidth: newBrowserWidth,
    );
  }
}

final uiProvider = NotifierProvider<UiNotifier, UiState>(
  UiNotifier.new,
);
