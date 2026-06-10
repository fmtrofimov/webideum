# AGENT LOG — WebIdeum

## Session: 2026-05-29 (Initial)

### Phase 1 — Scaffold + SSH/SFTP + File Manager [DONE]

- [x] `flutter create --platforms macos` — проект `app/`
- [x] Структура директорий: models, providers, services, widgets, screens
- [x] Rust `ssh_core` библиотека (ssh/sftp/ffi модули)
- [x] `build.sh` — компиляция + копирование `.dylib` в `app/macos/Frameworks/`
- [x] `pubspec.yaml` с зависимостями (flutter_riverpod, path_provider, sqflite, ffi)
- [x] `SshService` + `SshFileSystem` — Dart FFI мост к Rust
- [x] `LocalFileSystem` — dart:io для локальных файлов
- [x] `FileSystem` абстракция (listDir, readFile, writeFile)
- [x] `CacheService` — файловый кэш для проектов
- [x] Модели: `FileNode`, `EditorTab`, `ProjectConfig`
- [x] Провайдеры: `ProjectProvider` (local + ssh), `EditorProvider`
- [x] `WorkspaceScreen` — лейаут sidebar + editor + status bar
- [x] `FileSearchBar`, `FileTree` (+ Open Folder / SSH диалоги), `EditorTabs`, `StatusBar`

### Phase 2 — Editor + LSP [DONE]

- [x] `flutter_code_editor` с подсветкой 20+ языков (atom-one-dark)
- [x] Auto-closing: `()`, `[]`, `{}`, `""`, `''`, `` ` ``
- [x] `LspService` — JSON-RPC клиент (completion, definition, formatting, diagnostics)
- [x] Hotkeys: Cmd+S (save), Cmd+W (close tab), Cmd+F (search), Cmd+/ (comment)
- [x] Custom context menu (Go to Definition, Find in Folder, Format Code)
- [x] Status bar: goto line, cursor position, project mode (Local/SSH/None)

### Phase 3 — SSH/SFTP: полнота + отказоустойчивость [DONE]

- [x] Модалка "Синхронизировать проект?" при первом SSH-подключении (`SyncDialog`)
- [x] SFTP upload на Cmd+S (write-through: remote → local cache)
- [x] Offline-режим: перехват ошибок, `SshConnectionStatus` (Connected/Offline/Reconnecting)
- [x] Буферизация записей (`WriteBuffer` + flush при переподключении)
- [x] Auto-reconnect с exponential backoff
- [x] Статус-бар: цветовой индикатор (зелёный/жёлтый/красный) + счётчик pending writes
- [x] `readFile` fallback на локальный кэш при обрыве SSH

### Phase 4 — AI-мост + Drag-and-Drop [DONE]

- [x] Модалка "Синхронизировать проект?" при первом SSH-подключении (`SyncDialog`)
- [x] SFTP upload на Cmd+S (write-through: remote → local cache)
- [x] Offline-режим: перехват ошибок, `SshConnectionStatus` (Connected/Offline/Reconnecting)
- [x] Буферизация записей (`WriteBuffer` + flush при переподключении)
- [x] Auto-reconnect с exponential backoff
- [x] Статус-бар: цветовой индикатор (зелёный/жёлтый/красный) + счётчик pending writes
- [x] `readFile` fallback на локальный кэш при обрыве SSH

### Phase 4 — AI-мост + Drag-and-Drop [DONE]

- [x] `ChatMessage` + `ContextFile` модели
- [x] `AiService` — CLI executor (читает `~/.webideum/config.json`, spawn-ит процесс, stdin/stdout streaming)
- [x] `ChatNotifier` — состояние: история сообщений, контекст, стриминг ответа
- [x] `ChatPanel` — панель чата (320px, история сообщений + индикатор стриминга)
- [x] `ChatInput` — DragTarget для ContextFile, отправка сообщений
- [x] `ContextPill` — визуализация файлов контекста (путь + линии)
- [x] Контекстное меню в редакторе (right-click): Send to AI, Go to Definition, Format Code
- [x] Drag-and-Drop из редактора → чат (правая кнопка → Send to AI)
- [x] Интеграция в workspace: кнопка AI в статус-баре, хоткей Cmd+I

### Phase 5 — Встроенный браузер + инспектор [DONE]

- [x] `BrowserPanel` — WebView панель (400px, WKWebView) с URL-баром + навигация (back/forward/reload)

### Phase 6 — Файловые операции (Create, Rename, Delete, Copy, DnD, Copy Path) [DONE]

- [x] Rust FFI: `ideum_create_dir`, `ideum_rename`, `ideum_remove` (sftp mkdir/rename/unlink/rmdir)
- [x] `FileSystem` abstract: `createFile`, `createDirectory`, `rename`, `delete`, `copy`
- [x] `LocalFileSystem`: create/rename/delete (dart:io) + recursive copy
- [x] `SshFileSystem`: create/rename/delete/copy (SFTP через FFI, copy = read+write)
- [x] `ProjectNotifier`: `createFile`, `createDirectory`, `renameNode`, `deleteNode`, `copyNode`, `setClipboard`, `pasteFromClipboard`
- [x] `ProjectState.clipboardPath` — буфер обмена для Copy/Paste между нодами
- [x] **Контекстное меню в FileTree** (right-click): Open, New file, New folder, Rename, Copy, Paste, Copy path, Delete
- [x] **Rename inline**: TextField прямо на месте имени файла, submit/tap-outside подтверждает
- [x] **New file / New folder**: диалог с вводом имени
- [x] **Delete**: confirm-диалог
- [x] **Copy path**: копирует полный путь в системный буфер (SnackBar)
- [x] **Drag-and-drop в FileTree**: `LongPressDraggable<FileNode>` на файлах → `DragTarget<FileNode>` на папках (move)
- [x] `InspectorPanel` — нижняя панель с вкладками Console + Network
- [x] JS bridge: перехват `console.log/warn/error` через `webkit.messageHandlers`
- [x] JS bridge: перехват `fetch()` — method, url, status, duration
- [x] `LongPressDraggable<ContextFile>` из инспектора (логи + запросы → чат)
- [x] Right-click "Send to Chat" из инспектора
- [x] Интеграция в workspace: кнопка Browser в статус-баре, хоткей Cmd+B

### Build Status

```
ssh_core: cargo build --release ✅
flutter build macos --debug: ✅
flutter analyze: 0 errors, 0 warnings, 11 infos ✅
phase 1: scaffold + ssh + file manager ✅
phase 2: editor + lsp ✅
phase 3: ssh resilience + sync + offline ✅
phase 4: ai bridge + drag-drop ✅
phase 5: browser + inspector ✅
phase 6: file operations (create/rename/delete/copy/DnD) ✅
```
