# План разработки WebIdeum v1.2

## Архитектура проекта (монорепозиторий)

```
webideum/
├── app/                        # Flutter Desktop приложение
│   ├── lib/
│   │   ├── main.dart
│   │   ├── app.dart
│   │   ├── models/             # Модели данных
│   │   │   ├── file_node.dart
│   │   │   ├── editor_tab.dart
│   │   │   ├── project_config.dart
│   │   │   └── chat_message.dart
│   │   ├── providers/          # Состояние (Riverpod)
│   │   │   ├── project_provider.dart
│   │   │   ├── editor_provider.dart
│   │   │   ├── ssh_provider.dart
│   │   │   ├── chat_provider.dart
│   │   │   └── browser_provider.dart
│   │   ├── services/           # Сервисный слой
│   │   │   ├── ssh_service.dart        # FFI к ssh_core
│   │   │   ├── sftp_service.dart       # FFI к ssh_core
│   │   │   ├── lsp_service.dart        # LSP клиент (TCP/stdio)
│   │   │   ├── ai_service.dart         # AI CLI executor
│   │   │   ├── editor_service.dart     # Логика редактора
│   │   │   └── cache_service.dart      # Локальный кэш SQLite
│   │   ├── widgets/
│   │   │   ├── editor/
│   │   │   │   ├── code_editor.dart      # CodeField + LSP
│   │   │   │   ├── editor_tabs.dart      # Система вкладок
│   │   │   │   └── status_bar.dart       # Goto line + строка состояния
│   │   │   ├── file_explorer/
│   │   │   │   ├── file_tree.dart        # Дерево проекта
│   │   │   │   └── file_search_bar.dart  # Fuzzy search файлов
│   │   │   ├── chat/
│   │   │   │   ├── chat_panel.dart       # Чат с AI
│   │   │   │   ├── chat_input.dart       # Drag-and-drop target
│   │   │   │   └── context_pill.dart     # Визуализация контекста
│   │   │   ├── browser/
│   │   │   │   └── webview_panel.dart    # WebView + инспектор
│   │   │   └── common/
│   │   │       ├── context_menu.dart     # Кастомное контекстное меню
│   │   │       └── modal_dialog.dart     # Система модалок
│   │   └── screens/
│   │       └── workspace_screen.dart     # Главный экран
│   ├── macos/                  # macOS специфичная обёртка
│   ├── pubspec.yaml
│   └── analysis_options.yaml
│
├── ssh_core/                   # Нативная библиотека (Rust)
│   ├── Cargo.toml
│   └── src/
│       ├── ssh/                # SSH соединения
│       ├── sftp/               # SFTP файловые операции
│       └── ffi/                # C-совместимый FFI слой
│
└── MDs/
    ├── PLAN_1.md               # Этот файл
    └── AGENT.md                # Лог действий разработки
```

---

## Технологические решения

| Компонент | Технология | Обоснование |
|---|---|---|
| UI | Flutter Desktop (macOS) | Быстрая отрисовка, единый код |
| SSH/SFTP ядро | **Rust** | FFI в Dart, безопасность памяти, libssh2 |
| Текстовый редактор | `flutter_code_editor` + `flutter_highlight` | Подсветка, скобки, кавычки из коробки |
| LSP | `lsp_client` (Dart) или кастом | LSP по stdio |
| AI | CLI executor (настраиваемый) | gemini-cli, opencode, любой CLI |
| WebView | `webview_flutter` (WKWebView) | + JS injection для перехвата логов |
| Состояние | **Riverpod** + codegen | Промышленный стандарт Flutter |
| Кэш | SQLite (`sqflite`) + файловая система | Лёгкий, надёжный |

---

## SSH/SFTP ядро (Rust → Dart FFI)

Библиотека `ssh_core` экспортирует C-совместимые функции:

```rust
// ssh_core/src/ffi.rs

#[no_mangle]
pub extern "C" fn ideum_connect(
    host: *const c_char, port: u16,
    user: *const c_char, auth_type: u8,  // 0=password, 1=key
    creds: *const c_char,
) -> i64;  // session_id или -1

#[no_mangle]
pub extern "C" fn ideum_list_dir(
    session_id: i64, path: *const c_char,
) -> *mut c_char;  // JSON: [{name, type, size, mtime}, ...]

#[no_mangle]
pub extern "C" fn ideum_read_file(
    session_id: i64, path: *const c_char,
) -> *mut c_char;  // JSON: {content, mtime}

#[no_mangle]
pub extern "C" fn ideum_write_file(
    session_id: i64, path: *const c_char, content: *const c_char,
) -> bool;

#[no_mangle]
pub extern "C" fn ideum_free_string(s: *mut c_char);

#[no_mangle]
pub extern "C" fn ideum_disconnect(session_id: i64);
```

На стороне Dart — `dart:ffi` обёртка с типами `char*`, `int64`, `bool`.

---

## AI-мост через CLI

Вместо прямого вызова API, AI-чат работает как обёртка над произвольными CLI:

```
[Drag-and-Drop контекст]
        │
        ▼
[Формирование промпта с контекстом]
        │ (pipe stdin)
        ▼
[gemini-cli / opencode / любой CLI]
        │ (stdout stream)
        ▼
[Чат-интерфейс с streaming]
```

Конфигурация в `~/.webideum/config.json`:
```json
{
  "ai": {
    "cli": "opencode",
    "args": [],
    "model": "default"
  }
}
```

---

## Этапы реализации

### Phase 1 — Scaffold + SSH/SFTP + Файловый менеджер (~2-3 дня)

1. `flutter create` с macOS платформой
2. Rust `ssh_core` библиотека (connect, list_dir, read_file, write_file)
3. Dart FFI мост
4. Боковая панель: дерево файлов + fuzzy search
5. Система вкладок (tabs)
6. Локальный кэш (SQLite + файлы)

### Phase 2 — Редактор кода + LSP (~1-2 дня)

1. Code editor с подсветкой, автозакрытием, парными скобками
2. Хоткеи: Cmd+S, Cmd+F, Cmd+/, Cmd+W
3. Статус-бар с goto line
4. LSP клиент: автодополнение, ошибки, go-to-definition
5. Кастомное контекстное меню (без Copy/Paste)

### Phase 3 — SSH/SFTP: полнота + отказоустойчивость (~1 день)

1. Модалка "Синхронизировать проект?" при первом подключении
2. SFTP upload на Cmd+S
3. Offline-режим + буферизация + auto-reconnect

### Phase 4 — AI-мост + Drag-and-Drop (~2 дня)

1. Чат-панель с историей
2. DragSource из редактора (код + метаданные)
3. DropTarget в чате (автоматический контекст)
4. CLI executor для AI

### Phase 5 — Встроенный браузер + инспектор (~2-3 дня)

1. WebView панель (WKWebView)
2. JavaScript bridge: console.log + network interception
3. DragSource из инспектора элементов (DOM + логи)

---

## Общие принципы

- **Никаких сплит-экранов** — рабочая область монолитна
- **Никаких анимаций, размытий, миникарты**
- **Контекстное меню** содержит только: Go to Definition, Find in Folder, Format Code
- **Все нужное перед глазами** — без скрытых хоткеев
- **Отказоустойчивость** — при обрыве SSH интерфейс не блокируется
