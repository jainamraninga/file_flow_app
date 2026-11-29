# FileFlow

FileFlow is an offline-first Android document toolkit built with Flutter. It includes on-device image/text conversion, structural PDF page organization, PDF analysis, image/structure optimization, compression presets, metadata removal, and supported form/annotation flattening.

## Run

Install Flutter and Android Studio/Android SDK, then run:

```sh
flutter pub get
flutter run
```

Build a debug APK with `flutter build apk --debug`. The Android package name is `com.jaranis.fileflow`.

Choose documents through Android's system picker. Processing happens locally; output save/export uses Android's system document UI and sharing uses the Android sharesheet. Compression uses pdf_manipulator/pdf_oxide locally and preserves inputs. Image downsampling is lossy for the three quality presets; lossless mode does not intentionally reduce image quality.

See the [engine capability matrix](docs/PDF_ENGINE_CAPABILITIES.md), [measured compression run](docs/COMPRESSION_BENCHMARKS.md), [development status](docs/DEVELOPMENT_STATUS.md), [testing](docs/TESTING.md), and [known limitations](docs/KNOWN_LIMITATIONS.md).
