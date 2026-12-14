# أكـادمي السادس — نسخة Flutter

The app rebuilt in Flutter, step by step. The web app in the repository root stays the live app until this one is ready.

- Data: the same Firebase Realtime Database (read over its REST API for the public parts).
- Build: `.github/workflows/flutter.yml` makes a test APK on every push to `claude/flutter`.
- Local: `flutter create --platforms=android,ios --org iq.studentplatform --project-name akadmy .` once (adds the platform folders), then `flutter run`.
