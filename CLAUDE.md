# CLAUDE.md

Guidelines for working in this repository (UniChat, `~/Documents/GLMmanager/glm_chat_app`).

## Project Overview

UniChat is a Flutter desktop chat client (Linux/GTK primary target) that talks to
**two interchangeable AI providers** through their OpenAI-compatible
`chat/completions` APIs:

- **GLM** (Zhipu BigModel) — `https://open.bigmodel.cn/api/paas/v4/...`
- **OpenRouter** — `https://openrouter.ai/api/v1/...`

Features: streaming (SSE) responses, markdown rendering with code highlighting,
local persistent chat history (Hive), per-provider model catalogs that refresh
automatically from each provider's `/models` endpoint, editing/retrying
messages.

State management is **Riverpod** (StateNotifier), networking is **dio**
(`ResponseType.stream` for SSE). Persistence: Hive for chat history,
SharedPreferences for settings + model-catalog cache.

## Commands

```bash
flutter pub get                                    # after pulling / changing deps
dart run build_runner build --delete-conflicting-outputs   # regenerate *.g.dart (Hive + JSON)
flutter analyze                                    # must be 0 issues
flutter test                                       # unit + widget tests
flutter run -d linux                               # dev run
flutter build linux --release                      # release bundle
bash packaging/build-deb.sh                        # build .deb (runs flutter build itself)
sudo dpkg -i packaging/unichat_2.0.0-1_amd64.deb   # install
dpkg -L unichat                                    # verify installed files
```

Flutter SDK lives at `~/Documents/Flutter/flutter_sdk` and is on PATH.

After editing any file with `part '*.g.dart'` (`lib/models/*.dart`), re-run
build_runner — never hand-edit generated files. `analysis_options.yaml` excludes
`**/*.g.dart` from analysis.

## Architecture

```
lib/
├── main.dart                  entry: EnvService.init + ChatStorageService.init + ProviderScope
├── app.dart                   MaterialApp, dark ColorScheme, title 'UniChat'
├── config/providers.dart      AppProvider enum + ProviderDefinition table (URLs, defaults,
│                              fallback model lists, env key names, auth headers)
├── models/
│   ├── api_models.dart        JSON DTOs: ChatCompletionRequest/Response, ApiChatMessage,
│   │                          ChatChoice, TokenUsage, ApiError*  (all server fields nullable)
│   └── chat_message.dart      Hive-persisted ChatMessage (typeId 0)
├── services/
│   ├── env_service.dart       loads .env asset + ~/.config/unichat/env overrides
│   ├── model_catalog_service.dart  fetches /models, filters text->text & non-deprecated,
│   │                          sorts, caches in SharedPreferences (TTL 24h), fallback list
│   ├── chat_api_service.dart  sendMessage / sendMessageStream, ChatApiException,
│   │                          retry with backoff on 429 (non-stream path only);
│   │                          on GLM arrears (code 1113) retries once against the
│   │                          Coding Plan endpoint /api/coding/paas/v4, whose quota
│   │                          comes from a GLM Coding Plan subscription
│   ├── glm_error_codes.dart   GLM business error codes (1000-1321) → English texts;
│   │                          arrears + retryable-code constants
│   ├── sse_decoder.dart       StreamTransformer<List<int>, String> — chunk-safe UTF-8 +
│   │                          line buffering, builds `data:` events, stops at [DONE]
│   └── chat_storage_service.dart  MessageStore interface + Hive-backed implementation
├── providers/
│   ├── config_provider.dart   AppConfig + ConfigNotifier: active provider & model per
│   │                          provider, model catalogs, auto-refresh on start/switch
│   └── chat_provider.dart     ChatState + ChatNotifier: send/stream/edit/retry/clear
├── screens/                   chat_screen, settings_screen, model_picker_screen
└── widgets/                   message bubble/actions, markdown, input field, edit dialog
```

### Key invariants

- **Persistence format must not change casually**: Hive box name `chat_history`,
  `ChatMessage` typeId `0`, field order in the generated adapter. Renaming any of
  these destroys user history on upgrade.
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
- **Keys never live in code.** They come from `.env` (see below). Verify with:
  `grep -rn "<key-prefix>" lib test README.md CLAUDE.md packaging` → must be empty.

## API keys

`.env` (git-ignored, bundled as a Flutter asset — **it ends up inside the .deb**):

```
GLM_API_KEY=...
OPENROUTER_API_KEY=...
```

`~/.config/unichat/env` (optional, KEY=VALUE, `#` comments, optional quotes)
overrides `.env` per-user **without rebuilding** — the recommended way to rotate
keys on an installed package. `EnvService.get(key)` resolves: user file → .env →
empty string.

## Model catalog behaviour

On app start and on provider switch, `ConfigNotifier` shows the **cached**
list immediately (SharedPreferences `model_cache_glm|openrouter`, TTL 24 h),
then refreshes from the provider's `/models` endpoint in the background. On
network failure it keeps showing the cache; with no cache at all it falls back
to the static lists in `lib/config/providers.dart`. The UI surfaces which source
is active (fresh / cached / fallback) in Settings and in the model picker.

## Debian packaging

`packaging/build-deb.sh` builds the release bundle, stages it into
`packaging/.stage` (`/opt/unichat`, `/usr/bin/unichat` symlink, desktop entry,
hicolor icon), computes `Installed-Size`, and produces
`packaging/unichat_<version>-1_amd64.deb` via `dpkg-deb --build
--root-owner-group`. Control scripts (`packaging/DEBIAN/`) only refresh desktop
/icon caches — they never touch user data (`~/.local/share`, `~/.config`).

Bump the version in **both** `pubspec.yaml` and `packaging/DEBIAN/control` +
`build-deb.sh` (`VERSION=`) when releasing.
