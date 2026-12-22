# fud-bike-student

Flutter Student Mobile App for **FUD Campus Bike**.

## Architecture
- Feature-first layout under `lib/features/` (`auth`, `home`, `trip`, `wallet`, `history`, `safety`, `profile`), each with `data/`, `domain/`, and `presentation/`.
- Consumes shared package `fud_core` (`fud-bike-core`). Update `pubspec.yaml` to point to the `fud-bike-core` Git repository once pushed.
- Build flavors via entrypoints (`lib/main_dev.dart`, `lib/main_staging.dart`, `lib/main_prod.dart`) with optional `--dart-define=API_BASE_URL=...`.

## Run
```bash
flutter pub get
flutter run -t lib/main_dev.dart
```
