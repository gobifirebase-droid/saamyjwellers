# SJ-APP (Saamy Jewellers)

Clean Flutter client for the **sammy-jewellers** Firestore project.

## Run

```bash
cd D:\flutterprojects\SJ-APP
flutter pub get
flutter run
```

## Firebase

- Same project as the original app (`sammy-jewellers`) via `lib/firebase_options.dart` and `android/app/google-services.json`
- Bootstrap: `lib/core/firestore/firebase_bootstrap.dart` (persistence + 100MB cache)
- Shared client: `lib/core/firestore/firestore_client.dart`
- Repositories are registered once in `lib/app.dart` (Provider)

## Package

- Pub name: `sj_app`
- UI brand / Android applicationId unchanged for Firebase compatibility
