#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
POC="$ROOT/poc/qpdf_android"
EXAMPLE="$ROOT/poc/qpdf_flutter_poc/example"
DEVICE="${ANDROID_SERIAL:-emulator-5554}"
APP="com.jaranis.qpdf_flutter_poc_example"
REMOTE="/data/local/tmp"
REMOTE_FIXTURES="files/qpdf-test-fixtures"
HOST_TMP="$(mktemp -d)"
trap 'rm -rf "$HOST_TMP"' EXIT

adb -s "$DEVICE" get-state >/dev/null
cd "$EXAMPLE"
flutter build apk --debug
adb -s "$DEVICE" install -r build/app/outputs/flutter-apk/app-debug.apk >/dev/null
adb -s "$DEVICE" shell run-as "$APP" mkdir -p "$REMOTE_FIXTURES"

for fixture in \
  valid_text.pdf \
  damaged_xref_vector_font.pdf \
  damaged_xref_image.pdf \
  damaged_xref_forms_annotations.pdf \
  password_protected_upstream_qpdf.pdf \
  invalid_random_bytes.pdf \
  valid_medium_images_4_pages.pdf; do
  adb -s "$DEVICE" push "$POC/fixtures/$fixture" "$REMOTE/fileflow-$fixture" >/dev/null
  adb -s "$DEVICE" shell run-as "$APP" cp "$REMOTE/fileflow-$fixture" "$REMOTE_FIXTURES/$fixture"
done

# Deliberately malformed large input: exercise recovery scanning without storing a
# synthetic 32 MB binary in git or inflating either APK.
python3 - "$HOST_TMP/malformed_large.pdf" <<'PY'
import random, sys
rng = random.Random(60211)
with open(sys.argv[1], 'wb') as out:
    out.write(b'%PDF-1.7\n')
    remaining = 32 * 1024 * 1024
    while remaining:
        block = rng.randbytes(min(1024 * 1024, remaining))
        out.write(block)
        remaining -= len(block)
PY
adb -s "$DEVICE" push "$HOST_TMP/malformed_large.pdf" "$REMOTE/fileflow-malformed-large.pdf" >/dev/null
adb -s "$DEVICE" shell run-as "$APP" cp "$REMOTE/fileflow-malformed-large.pdf" "$REMOTE_FIXTURES/malformed_large.pdf"

flutter test integration_test/plugin_integration_test.dart -d "$DEVICE" --reporter expanded
