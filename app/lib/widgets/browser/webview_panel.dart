import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../providers/browser_provider.dart';
import '../../providers/chat_provider.dart';
import '../../providers/ui_provider.dart';
import '../../models/browser_entry.dart';
import 'inspector_panel.dart';

const _injectionJS = '''
(function() {
  if (window.__webideum_injected) return;
  window.__webideum_injected = true;

  // Define global postToBridge helper
  window.__webideum_postToBridge = function(message) {
    try {
      if (window.WebIdeumBridge && window.WebIdeumBridge.postMessage) {
        window.WebIdeumBridge.postMessage(message);
      } else if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.WebIdeumBridge) {
        window.webkit.messageHandlers.WebIdeumBridge.postMessage(message);
      }
    } catch(e) {}
  };

  // Console log bridge
  try {
    if (window.console) {
      var originalConsole = window.console;
      
      // Layer 1: Direct property override with delete
      ['log', 'warn', 'error', 'info', 'debug'].forEach(function(level) {
        try {
          if (typeof originalConsole[level] === 'function' && !originalConsole[level].__webideum_hooked) {
            var original = originalConsole[level];
            var hook = function() {
              var args = Array.prototype.slice.call(arguments);
              var msg = args.map(function(a) {
                try {
                  if (typeof a === 'object') return JSON.stringify(a);
                  return String(a);
                } catch(e) {
                  return String(a);
                }
              }).join(' ');
              window.__webideum_postToBridge(level + ':' + msg);
              try {
                original.apply(originalConsole, arguments);
              } catch(err) {}
            };
            hook.__webideum_hooked = true;
            
            try {
              delete originalConsole[level];
            } catch(e) {}
            try {
              originalConsole[level] = hook;
            } catch(e) {}
            if (originalConsole[level] !== hook) {
              try {
                Object.defineProperty(originalConsole, level, {
                  value: hook,
                  writable: true,
                  configurable: true,
                  enumerable: true
                });
              } catch(e) {}
            }
          }
        } catch(err) {}
      });
      
      // Layer 2: Whole console object replacement (if Layer 1 failed for log)
      if (window.console.log && !window.console.log.__webideum_hooked) {
        var customConsole = {};
        
        // Copy all properties
        try {
          Object.getOwnPropertyNames(originalConsole).forEach(function(key) {
            try {
              var desc = Object.getOwnPropertyDescriptor(originalConsole, key);
              if (desc) {
                Object.defineProperty(customConsole, key, desc);
              } else {
                customConsole[key] = originalConsole[key];
              }
            } catch(e) {
              customConsole[key] = originalConsole[key];
            }
          });
        } catch(e) {
          for (var key in originalConsole) {
            customConsole[key] = originalConsole[key];
          }
        }
        
        // Define hooks
        ['log', 'warn', 'error', 'info', 'debug'].forEach(function(level) {
          if (typeof originalConsole[level] === 'function') {
            var original = originalConsole[level];
            var hook = function() {
              var args = Array.prototype.slice.call(arguments);
              var msg = args.map(function(a) {
                try {
                  if (typeof a === 'object') return JSON.stringify(a);
                  return String(a);
                } catch(err) {
                  return String(a);
                }
              }).join(' ');
              window.__webideum_postToBridge(level + ':' + msg);
              try {
                original.apply(originalConsole, arguments);
              } catch(err) {}
            };
            hook.__webideum_hooked = true;
            
            Object.defineProperty(customConsole, level, {
              value: hook,
              writable: true,
              configurable: true,
              enumerable: true
            });
          }
        });
        
        try {
          delete window.console;
        } catch(e) {}
        try {
          Object.defineProperty(window, 'console', {
            value: customConsole,
            writable: true,
            configurable: true,
            enumerable: true
          });
        } catch(e) {
          window.console = customConsole;
        }
      }
    }
  } catch(e) {}

  // Network fetch bridge
  try {
    if (window.fetch && !window.fetch.__webideum_hooked) {
      var originalFetch = window.fetch;
      var hookFetch = function(input, init) {
        var url = '';
        var method = 'GET';
        if (typeof input === 'string') {
          url = input;
        } else if (input) {
          url = input.url || input.href || String(input);
          method = input.method || 'GET';
        }
        if (init && init.method) {
          method = init.method;
        }
        var start = Date.now();
        var id = 'net_' + Math.random().toString(36).substr(2, 9);
        window.__webideum_postToBridge('networkStart:' + id + '|' + method + '|' + url);
        return originalFetch.apply(this, arguments).then(function(response) {
          var duration = Date.now() - start;
          window.__webideum_postToBridge('networkEnd:' + id + '|' + response.status + '|' + duration);
          return response;
        }).catch(function(err) {
          var duration = Date.now() - start;
          window.__webideum_postToBridge('networkEnd:' + id + '|0|' + duration);
          throw err;
        });
      };
      hookFetch.__webideum_hooked = true;
      try {
        Object.defineProperty(window, 'fetch', {
          value: hookFetch,
          writable: true,
          configurable: true
        });
      } catch(e) {
        window.fetch = hookFetch;
      }
    }
  } catch(e) {}

  // Network XHR bridge
  try {
    if (window.XMLHttpRequest && window.XMLHttpRequest.prototype) {
      var proto = window.XMLHttpRequest.prototype;
      
      // Override open
      if (proto.open && !proto.open.__webideum_hooked) {
        var originalOpen = proto.open;
        var hookOpen = function(method, url) {
          this.__webideum_method = method;
          this.__webideum_url = url;
          this.__webideum_id = 'net_' + Math.random().toString(36).substr(2, 9);
          this.__webideum_start = Date.now();
          return originalOpen.apply(this, arguments);
        };
        hookOpen.__webideum_hooked = true;
        proto.open = hookOpen;
      }
      
      // Override send
      if (proto.send && !proto.send.__webideum_hooked) {
        var originalSend = proto.send;
        var hookSend = function() {
          var xhr = this;
          var id = xhr.__webideum_id || ('net_' + Math.random().toString(36).substr(2, 9));
          var method = xhr.__webideum_method || 'GET';
          var url = xhr.__webideum_url || '';
          var start = xhr.__webideum_start || Date.now();
          
          window.__webideum_postToBridge('networkStart:' + id + '|' + method + '|' + url);
          
          var ended = false;
          function endRequest(status) {
            if (ended) return;
            ended = true;
            var duration = Date.now() - start;
            window.__webideum_postToBridge('networkEnd:' + id + '|' + status + '|' + duration);
          }
          
          xhr.addEventListener('readystatechange', function() {
            if (xhr.readyState === 4) {
              endRequest(xhr.status || 0);
            }
          });

          xhr.addEventListener('load', function() {
            endRequest(xhr.status || 0);
          });

          xhr.addEventListener('error', function() {
            endRequest(0);
          });

          xhr.addEventListener('abort', function() {
            endRequest(0);
          });

          xhr.addEventListener('timeout', function() {
            endRequest(0);
          });
          
          return originalSend.apply(this, arguments);
        };
        hookSend.__webideum_hooked = true;
        proto.send = hookSend;
      }
    }
  } catch(e) {}

  // HTML Element Inspector
  var hoveredEl = null;
  var origOutline = '';
  var origBg = '';
  var active = false;

  function onMouseOver(e) {
    if (!active) return;
    if (hoveredEl) {
      clearHighlight();
    }
    hoveredEl = e.target;
    origOutline = hoveredEl.style.outline;
    origBg = hoveredEl.style.backgroundColor;
    hoveredEl.style.outline = '2px dashed rgba(230, 126, 34, 0.9)';
    hoveredEl.style.backgroundColor = 'rgba(230, 126, 34, 0.15)';
  }

  function onMouseOut(e) {
    if (!active) return;
    if (e.target === hoveredEl) {
      clearHighlight();
    }
  }

  function clearHighlight() {
    if (hoveredEl) {
      hoveredEl.style.outline = origOutline;
      hoveredEl.style.backgroundColor = origBg;
      hoveredEl = null;
    }
  }

  function onClick(e) {
    if (!active) return;
    e.preventDefault();
    e.stopPropagation();
    
    var el = e.target;
    var html = el.outerHTML;
    
    window.__webideum_postToBridge('inspect:' + html);
    setInspectMode(false);
    window.__webideum_postToBridge('inspect_mode_off');
  }

  function setInspectMode(enable) {
    active = enable;
    if (!enable) {
      clearHighlight();
    }
  }

  window.__webideum_setInspectMode = setInspectMode;

  if (!window.__webideum_listeners_added) {
    window.__webideum_listeners_added = true;
    document.addEventListener('mouseover', onMouseOver, true);
    document.addEventListener('mouseout', onMouseOut, true);
    document.addEventListener('click', onClick, true);
  }

  // Trigger test logs
  console.log("WebIdeum: Browser bridge successfully connected!");
  console.warn("WebIdeum: Test warning!");
})();
''';

class BrowserPanel extends ConsumerStatefulWidget {
  const BrowserPanel({super.key});

  @override
  ConsumerState<BrowserPanel> createState() => _BrowserPanelState();
}

class _BrowserPanelState extends ConsumerState<BrowserPanel> {
  WebViewController? _controller;
  final _urlController = TextEditingController();
  bool _inspectorVisible = false;
  double _inspectorHeight = 220.0;

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _initWebView(String url) async {
    final ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent('Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36')
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (_) {
          ref.read(browserProvider.notifier).setLoading(true);
          _injectJS();
        },
        onPageFinished: (_) async {
          ref.read(browserProvider.notifier).setLoading(false);
          final canGoBack = await _controller?.canGoBack() ?? false;
          final canGoForward = await _controller?.canGoForward() ?? false;
          ref.read(browserProvider.notifier).setNavigation(canGoBack, canGoForward);
          _injectJS();
          _updateUrl();
          
          final isInspect = ref.read(browserProvider).isInspectMode;
          _updateInspectModeInWebView(isInspect);
        },
      ))
      ..addJavaScriptChannel('WebIdeumBridge', onMessageReceived: (msg) {
        _handleBridgeMessage(msg.message);
      });

    setState(() => _controller = ctrl);
    await ctrl.loadRequest(Uri.parse(_normalizeUrl(url)));
    ref.read(browserProvider.notifier).setUrl(url);
  }

  void _injectJS() {
    debugPrint("Injecting JS into WebView...");
    _controller?.runJavaScript(_injectionJS).then((_) {
      debugPrint("JS Injected successfully.");
    }).catchError((e) {
      debugPrint("JS Injection failed: $e");
    });
  }

  void _updateInspectModeInWebView(bool active) {
    _controller?.runJavaScript('if (window.__webideum_setInspectMode) window.__webideum_setInspectMode($active);');
  }

  void _handleBridgeMessage(String raw) {
    debugPrint("Bridge received raw message: $raw");
    final parts = raw.split(':');
    if (parts.isEmpty) return;
    final type = parts[0];
    final data = parts.length > 1 ? parts.sublist(1).join(':') : '';

    switch (type) {
      case 'log':
      case 'info':
      case 'debug':
        ref.read(browserProvider.notifier).addLog('log', data);
      case 'warn':
        ref.read(browserProvider.notifier).addLog('warn', data);
      case 'error':
        ref.read(browserProvider.notifier).addLog('error', data);
      case 'networkStart':
        final netParts = data.split('|');
        if (netParts.length >= 3) {
          final id = netParts[0];
          final method = netParts[1];
          final url = netParts.sublist(2).join('|');
          ref.read(browserProvider.notifier).addNetworkRequest(id, method, url);
        }
      case 'networkEnd':
        final netParts = data.split('|');
        if (netParts.length >= 3) {
          ref.read(browserProvider.notifier).updateNetworkRequest(
            netParts[0], int.tryParse(netParts[1]) ?? 0, int.tryParse(netParts[2]) ?? 0,
          );
        }
      case 'inspect':
        ref.read(browserProvider.notifier).setSelectedHtml(data);
      case 'inspect_mode_off':
        ref.read(browserProvider.notifier).setInspectMode(false);
    }
  }

  Future<void> _updateUrl() async {
    final currentUrl = await _controller?.currentUrl();
    if (currentUrl != null) {
      _urlController.text = currentUrl;
      ref.read(browserProvider.notifier).setUrl(currentUrl);
    }
  }

  String _normalizeUrl(String url) {
    if (url.isEmpty) return 'https://www.google.com';
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      return 'https://$url';
    }
    return url;
  }

  Future<void> _navigate(String url) async {
    final ctrl = _controller;
    if (ctrl == null) {
      await _initWebView(url);
    } else {
      await ctrl.loadRequest(Uri.parse(_normalizeUrl(url)));
    }
    _urlController.text = url;
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(browserProvider);
    final uiState = ref.watch(uiProvider);
    final screenWidth = MediaQuery.of(context).size.width;
    final resolved = uiState.resolveWidths(screenWidth);

    return Container(
      width: resolved.browserWidth,
      color: const Color(0xFF0F0B09),
      child: Stack(
        children: [
          // Main layout content
          Positioned.fill(
            child: Column(
              children: [
                _buildToolbar(state),
                Expanded(
                  child: _controller == null
                      ? _buildWelcome()
                      : WebViewWidget(controller: _controller!),
                ),
                if (_inspectorVisible)
                  Container(
                    height: _inspectorHeight,
                    decoration: const BoxDecoration(
                      border: Border(top: BorderSide(color: Color(0xFF1E140D), width: 1.5)),
                    ),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: InspectorPanel(
                            onDragToChat: (entry) {
                              final contextFile = ref.read(browserProvider.notifier).logToContextFile(entry);
                              ref.read(chatProvider.notifier).addContextFile(contextFile);
                            },
                          ),
                        ),
                        // Drag handle for resizing inspector height (top border of inspector)
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 0,
                          height: 6,
                          child: MouseRegion(
                            cursor: SystemMouseCursors.resizeUpDown,
                            child: GestureDetector(
                              behavior: HitTestBehavior.translucent,
                              onVerticalDragUpdate: (details) {
                                setState(() {
                                  _inspectorHeight = (_inspectorHeight - details.delta.dy).clamp(100.0, 600.0);
                                });
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                _buildInspectorToggle(),
              ],
            ),
          ),
          // Drag handle for resizing panel width (left border of browser panel)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 8,
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeLeftRight,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragUpdate: (details) {
                  ref.read(uiProvider.notifier).updateBrowserWidth(details.delta.dx, screenWidth);
                },
                child: Container(
                  width: 8,
                  decoration: const BoxDecoration(
                    color: Colors.transparent,
                    border: Border(
                      left: BorderSide(color: Color(0xFF1E140D), width: 1.5),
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

  Widget _buildToolbar(BrowserState state) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: const BoxDecoration(
        color: Color(0xFF0A0705),
        border: Border(bottom: BorderSide(color: Color(0xFF1E140D), width: 1.5)),
      ),
      child: Row(
        children: [
          const SizedBox(width: 4), // margin from left drag handle
          _iconButton(Icons.arrow_back_ios_new_rounded, state.canGoBack, () => _controller?.goBack()),
          const SizedBox(width: 4),
          _iconButton(Icons.arrow_forward_ios_rounded, state.canGoForward, () => _controller?.goForward()),
          const SizedBox(width: 4),
          _iconButton(Icons.refresh_rounded, true, () => _controller?.reload()),
          const SizedBox(width: 4),
          _iconButton(
            Icons.ads_click_rounded,
            true,
            () {
              final active = !state.isInspectMode;
              ref.read(browserProvider.notifier).setInspectMode(active);
              if (active) {
                ref.read(browserProvider.notifier).setInspectorTab(InspectorTab.elements);
                setState(() {
                  _inspectorVisible = true;
                });
              }
              _updateInspectModeInWebView(active);
            },
            color: state.isInspectMode ? const Color(0xFFE67E22) : const Color(0xFF8A8A8A),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 28, // height matches the button hit targets perfectly
              child: TextField(
                controller: _urlController,
                onSubmitted: _navigate,
                textAlignVertical: TextAlignVertical.center,
                style: const TextStyle(color: Color(0xFFCCCCCC), fontSize: 12),
                decoration: InputDecoration(
                  hintText: 'Enter URL...',
                  hintStyle: const TextStyle(color: Color(0xFF5A5A5A), fontSize: 12),
                  filled: true,
                  fillColor: const Color(0xFF1A120B),
                  contentPadding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(4),
                    borderSide: const BorderSide(color: Color(0xFF1E140D), width: 1),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(4),
                    borderSide: const BorderSide(color: Color(0xFF1E140D), width: 1),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(4),
                    borderSide: const BorderSide(color: Color(0xFFE67E22), width: 1),
                  ),
                  suffixIconConstraints: const BoxConstraints(
                    minWidth: 26,
                    minHeight: 26,
                    maxWidth: 26,
                    maxHeight: 26,
                  ),
                  suffixIcon: state.isLoading
                      ? const Center(
                          child: SizedBox(
                            width: 12, height: 12,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.5,
                              color: Color(0xFFE67E22),
                            ),
                          ),
                        )
                      : const SizedBox(width: 26, height: 26),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _iconButton(IconData icon, bool enabled, VoidCallback onTap, {Color? color}) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          color: Colors.transparent,
        ),
        child: Icon(
          icon,
          size: 15,
          color: enabled ? (color ?? const Color(0xFFCCCCCC)) : const Color(0xFF3A3A3A),
        ),
      ),
    );
  }

  Widget _buildWelcome() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.language_rounded, size: 32, color: Color(0xFFE67E22)),
          const SizedBox(height: 8),
          const Text(
            'Enter a URL to browse',
            style: TextStyle(color: Color(0xFF5A5A5A), fontSize: 13),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 220,
            height: 32,
            child: TextField(
              onSubmitted: _navigate,
              style: const TextStyle(color: Color(0xFFCCCCCC), fontSize: 13),
              decoration: InputDecoration(
                hintText: 'https://example.com',
                hintStyle: const TextStyle(color: Color(0xFF5A5A5A), fontSize: 13),
                filled: true,
                fillColor: const Color(0xFF0A0705),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide: const BorderSide(color: Color(0xFF1E140D), width: 1),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide: const BorderSide(color: Color(0xFF1E140D), width: 1),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide: const BorderSide(color: Color(0xFFE67E22), width: 1),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInspectorToggle() {
    return GestureDetector(
      onTap: () => setState(() => _inspectorVisible = !_inspectorVisible),
      child: Container(
        height: 26,
        decoration: const BoxDecoration(
          color: Color(0xFF0A0705),
          border: Border(top: BorderSide(color: Color(0xFF1E140D), width: 1.5)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              _inspectorVisible ? Icons.expand_more_rounded : Icons.expand_less_rounded,
              size: 15, color: const Color(0xFF5A5A5A),
            ),
            const SizedBox(width: 4),
            const Text(
              'Inspector',
              style: TextStyle(color: Color(0xFF5A5A5A), fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }
}
