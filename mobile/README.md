# AskMedi mobile

The AskMedi app for Android and iOS, built with Flutter. It talks to the same API as the web app: sign in, streamed answers with numbered source citations, the medicine check, chat history, and settings.

## Run

```sh
flutter pub get
flutter run                                              # uses the deployed API
flutter run --dart-define=API_BASE=http://10.0.2.2:8000  # Android emulator against a local API
```

`10.0.2.2` is the host machine as seen from the Android emulator. Debug builds allow plain HTTP for this; release builds allow HTTPS only.

## Check

```sh
flutter analyze
flutter test
```

## Layout

| Folder | What it holds |
| --- | --- |
| `lib/api` | HTTP client, token refresh, SSE parsing, models |
| `lib/auth` | Session state (signed in, signed out, consent) |
| `lib/chat` | Chat controller and the pure event-to-turn reducer |
| `lib/pages` | Screens: auth, consent, chat, history, settings |
| `lib/widgets` | Answer, medicine check, safety cards, composer |
| `lib/ui` | Glass surfaces, buttons, backdrop, brand mark |
| `lib/theme` | Design tokens and the Material theme built from them |

The refresh token is kept in the platform keystore (`flutter_secure_storage`); the access token stays in memory.
