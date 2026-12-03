# Isolated DOCX-to-PDF proof of concept

This experiment is not part of the production route graph. It uses the trial version of Aspose.Words for Android, so generated PDFs are watermarked and the trial has document-size limits. Do not distribute its output as a product conversion.

Run the standalone Flutter screen with:

```sh
flutter run -t lib/phase5a_main.dart
```

Build the experiment entrypoint with:

```sh
flutter build apk --debug -t lib/phase5a_main.dart
flutter build apk --release --split-per-abi -t lib/phase5a_main.dart
```

The local fixtures and LibreOffice reference files are under `fixtures/`; see their README for provenance. Results, exact build sizes, known defects, and unverified checks are in [`docs/PHASE_5A_FEASIBILITY.md`](../../docs/PHASE_5A_FEASIBILITY.md).
