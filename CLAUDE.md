# CLAUDE.md

Guidelines for working in this repository (UniChat, `~/Documents/GLMmanager/glm_chat_app`).

## Project Overview

UniChat is a Flutter desktop chat client (Linux/GTK primary target) that talks to
**two interchangeable AI providers** through their OpenAI-compatible
`chat/completions` APIs:

- **GLM** (Zhipu BigModel) — `https://open.bigmodel.cn/api/paas/v4/...`
- **OpenRouter** — `https://openrouter.ai/api/v1/...`

Features: streaming (SSE) responses, markdown rendering with a homegrown code
highlighter (One Dark palette), chat history drawer with archived chats,
per-provider model catalogs that refresh automatically from each provider's
`/models` endpoint, editing/retrying messages, file attachments of any type
(images go out as multimodal `image_url` parts, text files are folded into
the prompt, binaries travel as a note), clipboard screenshot paste (Ctrl+V),
and a Settings-switched UI language (English / Русский).

State management is **Riverpod** (StateNotifier), networking is **dio**
(`ResponseType.stream` for SSE). Persistence: Hive for the current chat and the
conversation archive, SharedPreferences for settings (API keys, font sizes,
model picks) + model-catalog cache.

## Commands

```bash
flutter pub get                                    # after pulling / changing deps
dart run build_runner build --delete-conflicting-outputs   # regenerate *.g.dart (Hive + JSON)
flutter analyze                                    # must be 0 issues
flutter test                                       # unit + widget tests
flutter run -d linux                               # dev run
flutter build linux --release                      # release bundle
bash packaging/build-deb.sh                        # build .deb (runs flutter build itself)
sudo dpkg -i packaging/unichat_2.1.0-1_amd64.deb   # install
dpkg -L unichat                                    # verify installed files
```

Flutter SDK lives at `~/Documents/Flutter/flutter_sdk` and is on PATH.

After editing any file with `part '*.g.dart'` (`lib/models/*.dart`), re-run
build_runner — never hand-edit generated files. `analysis_options.yaml` excludes
`**/*.g.dart` from analysis.

## Architecture

```
lib/
├── main.dart                  entry: ChatStorageService.init + ConversationStorageService.init + ProviderScope
├── app.dart                   MaterialApp, dark ColorScheme, title 'UniChat'
├── config/providers.dart      AppProvider enum + ProviderDefinition table (URLs, defaults,
│                              fallback model lists, key-check URL, auth headers)
├── l10n/app_strings.dart      AppLanguage enum + AppStrings: every UI string in
│                              English/Russian (plurals + dates included); reached
│                              via configProvider — no context l10n lookup
├── models/
│   ├── api_models.dart        JSON DTOs: ChatCompletionRequest/Response, ApiChatMessage
│   │                          (content string OR multimodal contentParts), TokenUsage, ApiError*
│   ├── chat_message.dart      Hive-persisted ChatMessage (typeId 0, attachments = field 7)
│   ├── conversation.dart      Hive-persisted Conversation archive entry (typeId 1)
│   └── chat_attachment.dart   ChatAttachment (typeId 2): name/mime + text or base64 payload
├── services/
│   ├── hive_recovery.dart    openBoxRecoverably: a corrupt box file (unknown typeId,
│   │                          broken frame) is renamed to <box>.hive.corrupt and a
│   │                          fresh box opens — startup must never die on bad data;
│   │                          wraps the open in runZonedGuarded because Hive mirrors
│   │                          open failures into an orphaned completer future
│   ├── model_catalog_service.dart  fetches /models (apiKey param), filters text->text &
│   │                          non-deprecated, sorts, caches in SharedPreferences (TTL 24h)
│   ├── chat_api_service.dart  sendMessage / sendMessageStream, ChatApiException,
│   │                          retry with backoff on 429 (non-stream path only);
│   │                          on GLM arrears (code 1113) retries once against the
│   │                          Coding Plan endpoint /api/coding/paas/v4; folds text
│   │                          attachments into the prompt and images into image_url parts
│   ├── glm_error_codes.dart   GLM business error codes (1000-1321) → English texts;
│   │                          arrears + retryable-code constants
│   ├── api_key_validator.dart format precheck (GLM/OpenRouter shapes) + one live
│   │                          authenticated GET; verdicts: valid/invalid/missing/…
│   ├── sse_decoder.dart       StreamTransformer<List<int>, String> — chunk-safe UTF-8 +
│   │                          line buffering, builds `data:` events, stops at [DONE]
│   ├── chat_storage_service.dart        MessageStore — Hive box `chat_history` (current chat)
│   └── conversation_storage_service.dart ConversationStore — Hive box `conversations`
├── providers/
│   ├── config_provider.dart   AppConfig + ConfigNotifier: active provider & model per
│   │                          provider, per-provider API keys, message/code font sizes,
│   │                          model catalogs; one-time legacy env-key import
│   ├── chat_provider.dart     ChatState + ChatNotifier: send/stream/edit/retry/clear,
│   │                          reloadMessages() for the history drawer
│   └── history_provider.dart  HistoryState + HistoryNotifier: newChat (archive + fresh),
│                              openConversation (archive current, restore picked),
│                              deleteConversation, clearHistory
├── screens/                   chat_screen (drawer + "+" new chat), settings_screen
│                              (API key field w/ live validation, Appearance sliders),
│                              model_picker_screen
└── widgets/                   message bubble/actions, markdown_message + code_highlighter
                               (own scanner — `highlight` pub packages are Dart-3-dead),
                               chat_input_field (attach + chips), chat_history_drawer
```

### Key invariants

- **Persistence format must not change casually**: Hive box `chat_history`,
  `ChatMessage` typeId `0` with field order 0–6 (field 7 `attachments` is
  append-only), `Conversation` typeId `1`, `ChatAttachment` typeId `2`, box
  `conversations`. Renaming any of these destroys user history on upgrade.
- **`chat_history` holds only the currently open chat**; archived chats live in
  `conversations`. Old 2.0 data simply becomes the current chat on upgrade.
- **`ChatState.copyWith` uses a sentinel** (`_unset`) so that passing
  `errorMessage: null` really clears the field instead of meaning "keep". Follow
  that pattern for any new nullable state field.
- **Config is read per-request** (`ref.read(configProvider)` inside ChatNotifier),
  so switching provider/model mid-session takes effect on the next message.
- **Model ids differ per provider** (`glm-5.3` vs `z-ai/glm-5.3`) — the selected
  model is stored per provider (`model_glm` / `model_openrouter` prefs keys).
- **GLM has two chat endpoints**: `/api/paas/v4` (pay-as-you-go balance) and
  `/api/coding/paas/v4` (GLM Coding Plan subscription). The service starts with
  the former and falls back to the latter only on error code 1113 (arrears).
  Only codes 1302/1305 count as retryable rate limits — GLM reports arrears,
  expired plans and quota caps with HTTP 429 too.
- **Keys never live in code or in the package.** They are entered in Settings
  and stored only in SharedPreferences (`api_key_glm` / `api_key_openrouter`).

## API keys

The only storage is SharedPreferences, filled from the Settings screen (one
field per active provider, obscured, with live validation: green check when the
provider accepts the key, red cross when missing/malformed/rejected —
`api_key_validator.dart`). Until a GLM key is entered its model catalog shows
the fallback list; entering the key refreshes it automatically.

For upgrades from ≤ 2.0, `ConfigNotifier.importLegacyKeysOnce` reads
`~/.config/unichat/env` (then the project `.env`) **once** into preferences
(flag `legacy_keys_imported`) — after that those files are ignored and can be
deleted. There is no `.env` asset and no flutter_dotenv dependency anymore, so
the .deb contains no keys at all.

## Attachments

`file_picker` next to the send button accepts **any** file (no extension
filter). What travels to the model is decided by `ChatAttachment.fromBytes`
from content, not the name: images (extension or magic bytes, ≤ 5 MB) go out
as `image_url` data-URL parts (multimodal model needed — text-only models
answer with a provider error in the standard dialog); valid UTF-8 ≤ 200 KB is
folded into the prompt as `Attached file \`name\`:` fenced blocks; anything
else (PDF/ZIP/…) keeps only name+size (`@HiveField(4) byteSize`) and the model
gets a one-line note that the file exists.

Ctrl+V in the input field pastes from the system clipboard: a PNG screenshot
(probed via `wl-paste`, then `xclip`) becomes an image attachment chip, plain
text is inserted at the caret.

## Model catalog behaviour

On app start and on provider switch, `ConfigNotifier` shows the **cached**
list immediately (SharedPreferences `model_cache_glm|openrouter`, TTL 24 h),
then refreshes from the provider's `/models` endpoint in the background (GLM's
endpoint needs the stored key; OpenRouter's is public). On network failure it
keeps showing the cache; with no cache at all it falls back to the static lists
in `lib/config/providers.dart`. The UI surfaces which source is active
(fresh / cached / fallback) in Settings and in the model picker.

## Code highlighting

`lib/widgets/code_highlighter.dart` is a hand-written single-pass scanner
(strings with escapes, line/block/triple-quote comments, numbers, keywords,
calls, types, markup tags) with per-language tables (dart, python, js/ts, java,
go, c/cpp, csharp, kotlin, rust, php, ruby, bash, json, yaml, toml, sql,
html/xml, css) and an One Dark palette. The `highlight`/`highlighting` pub
packages do not resolve on Dart 3 (SDK bound `<3.0.0`) — do not add them.
Message/code font sizes are user settings (12–24) stored in
`font_message` / `font_code` prefs and wired through `MarkdownMessage`.

## Debian packaging

`packaging/build-deb.sh` builds the release bundle, stages it into
`packaging/.stage` (`/opt/unichat`, `/usr/bin/unichat` symlink, desktop entry,
hicolor icon), computes `Installed-Size`, and produces
`packaging/unichat_<version>-1_amd64.deb` via `dpkg-deb --build
--root-owner-group`. Control scripts (`packaging/DEBIAN/`) only refresh desktop
/icon caches — they never touch user data (`~/.local/share`, `~/.config`).

Bump the version in **both** `pubspec.yaml` and `packaging/DEBIAN/control` +
`build-deb.sh` (`VERSION=`) when releasing.
