# UniChat

A Flutter desktop chat client for AI providers — **GLM (BigModel)** and
**OpenRouter** — with streaming responses, markdown rendering with
syntax-highlighted code blocks, message editing, and local chat history.

## Features

- Two providers, one chat: switch between GLM (BigModel) and OpenRouter at
  any time — the provider and model are shown in the app bar
- **Automatic model list updates**: the list of available models is fetched
  from the provider API on startup (and on provider switch), cached for 24 h,
  and falls back to a built-in snapshot when offline
- Searchable model picker with context-length info
- SSE streaming responses
- Markdown rendering with syntax-highlighted code blocks and copy button
- Message editing and regeneration, copy actions
- Chat history persisted locally (Hive) — survives restarts
- Rate-limit-aware retry with exponential backoff (non-streaming path)

## Getting started

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run -d linux
```

## Configuration

API keys live in `.env` (git-ignored, bundled as a Flutter asset):

```
GLM_API_KEY=...
OPENROUTER_API_KEY=...
```

A user-level override file `~/.config/unichat/env` (same `KEY=VALUE` format)
takes precedence over the bundled values, so keys can be rotated without
rebuilding. See `.env.example` for the template.

## Building the .deb package

```bash
bash packaging/build-deb.sh
sudo dpkg -i packaging/unichat_2.0.0-1_amd64.deb
```

Installs to `/opt/unichat` with a `/usr/bin/unichat` symlink, a desktop
entry and an icon.

## Project structure

```
lib/
  app.dart                    # MaterialApp (dark Material 3)
  main.dart                   # entry point: env + Hive init
  config/providers.dart       # provider catalog: endpoints, auth, fallback models
  models/                     # chat_message (Hive), api_models (wire format)
  providers/                  # Riverpod state: config (provider/model/catalogs), chat
  services/                   # chat API + SSE decoder, model catalog, storage, env
  screens/                    # chat, settings, model picker
  widgets/                    # message bubble, markdown, input field, actions
```

## Dependencies

Flutter >= 3.38, Dart >= 3.10. See `pubspec.yaml`.
