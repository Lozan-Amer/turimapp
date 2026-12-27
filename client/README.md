# TurimApp client (Flutter, web first)

## First time

1. In the Firebase console, enable the Email/Password sign-in method and add a web app.
2. Copy `config/example.json` to `config/dev.json` and fill in the values that Firebase shows.
   Git ignores `config/dev.json`.
3. `flutter pub get`

## Run

Start the server first (see `server/README.md`), and then:

    flutter run -d chrome --web-port 8080 --dart-define-from-file=config/dev.json

The port matters: the server accepts calls only from `http://localhost:8080`.

## Checks

    dart format --output=none --set-exit-if-changed .
    flutter analyze
    flutter test --coverage
