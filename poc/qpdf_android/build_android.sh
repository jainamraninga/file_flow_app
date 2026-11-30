#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
POC="$ROOT/poc/qpdf_android"
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
: "${SDK:?Set ANDROID_HOME or ANDROID_SDK_ROOT}"
NDK="$SDK/ndk/28.2.13676358"
CMAKE="$SDK/cmake/3.22.1/bin/cmake"
NINJA="$SDK/cmake/3.22.1/bin/ninja"
VENDOR="$POC/vendor"

mkdir -p "$VENDOR/qpdf-12.4.2" "$VENDOR/libjpeg-turbo-3.2.1"
if [[ ! -f "$VENDOR/qpdf-12.4.2/CMakeLists.txt" ]]; then
  if [[ ! -f "$VENDOR/qpdf-12.4.2.tar.gz" ]]; then
    curl -fL https://github.com/qpdf/qpdf/releases/download/v12.4.2/qpdf-12.4.2.tar.gz \
      -o "$VENDOR/qpdf-12.4.2.tar.gz"
  fi
  echo '8a58af5b6141319287c1883bec8bd1bd545b7567b7fc5e6ce5d25a1c85f36397  '"$VENDOR/qpdf-12.4.2.tar.gz" | shasum -a 256 --check -
  tar -xzf "$VENDOR/qpdf-12.4.2.tar.gz" -C "$VENDOR/qpdf-12.4.2" --strip-components=1
fi
if [[ ! -f "$VENDOR/libjpeg-turbo-3.2.1/CMakeLists.txt" ]]; then
  if [[ ! -f "$VENDOR/libjpeg-turbo-3.2.1.tar.gz" ]]; then
    curl -fL https://github.com/libjpeg-turbo/libjpeg-turbo/releases/download/3.2.1/libjpeg-turbo-3.2.1.tar.gz \
      -o "$VENDOR/libjpeg-turbo-3.2.1.tar.gz"
  fi
  echo 'c27ad72a68da151177929aa969ae773a2da5ac2af9ce946079314fdac8cece7f  '"$VENDOR/libjpeg-turbo-3.2.1.tar.gz" | shasum -a 256 --check -
  tar -xzf "$VENDOR/libjpeg-turbo-3.2.1.tar.gz" -C "$VENDOR/libjpeg-turbo-3.2.1" --strip-components=1
fi

# qpdf static objects must be position-independent when embedded in Android JNI.
python3 - "$VENDOR/qpdf-12.4.2/libqpdf/CMakeLists.txt" <<'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1])
s = p.read_text()
old = "if(NOT BUILD_STATIC_LIBS)\n  set(OBJECT_LIB_IS_PIC ON)"
new = "if(NOT BUILD_STATIC_LIBS OR ANDROID)\n  set(OBJECT_LIB_IS_PIC ON)"
if old in s:
    p.write_text(s.replace(old, new, 1))
elif new not in s:
    raise SystemExit("Expected qpdf PIC option block was not found")
PY

for ABI in arm64-v8a armeabi-v7a x86_64; do
  SYS="$POC/sysroot/$ABI"
  JPEG_BUILD="$POC/build/jpeg-$ABI"
  QPDF_BUILD="$POC/build/qpdf-$ABI"
  "$CMAKE" -S "$VENDOR/libjpeg-turbo-3.2.1" -B "$JPEG_BUILD" -G Ninja \
    -DCMAKE_MAKE_PROGRAM="$NINJA" \
    -DCMAKE_TOOLCHAIN_FILE="$NDK/build/cmake/android.toolchain.cmake" \
    -DANDROID_ABI="$ABI" -DANDROID_PLATFORM=android-21 \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
    -DCMAKE_INSTALL_PREFIX="$SYS" -DENABLE_SHARED=OFF -DENABLE_STATIC=ON \
    -DWITH_SIMD=OFF -DWITH_TURBOJPEG=OFF -DWITH_TOOLS=OFF -DWITH_TESTS=OFF
  "$CMAKE" --build "$JPEG_BUILD" --parallel 4
  "$CMAKE" --install "$JPEG_BUILD"
  "$CMAKE" -S "$VENDOR/qpdf-12.4.2" -B "$QPDF_BUILD" -G Ninja \
    -DCMAKE_MAKE_PROGRAM="$NINJA" \
    -DCMAKE_TOOLCHAIN_FILE="$NDK/build/cmake/android.toolchain.cmake" \
    -DANDROID_ABI="$ABI" -DANDROID_PLATFORM=android-21 \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
    -DCMAKE_PREFIX_PATH="$SYS" -DCMAKE_FIND_ROOT_PATH="$SYS" \
    -DCMAKE_INCLUDE_PATH="$SYS/include" -DCMAKE_LIBRARY_PATH="$SYS/lib" \
    -DLIBJPEG_STATIC_PATH="$SYS/lib/libjpeg.a" -DSTATIC_JPEG=ON \
    -DBUILD_DOC=OFF -DBUILD_SHARED_LIBS=OFF -DBUILD_STATIC_LIBS=ON \
    -DUSE_IMPLICIT_CRYPTO=ON -DALLOW_CRYPTO_NATIVE=ON -DREQUIRE_CRYPTO_NATIVE=ON \
    -DGENERATE_AUTO_JOB=OFF -DENABLE_QTC=OFF -DREQUIRE_SHELLS=OFF \
    -DINSTALL_PKGCONFIG=OFF -DINSTALL_CMAKE_PACKAGE=OFF -DINSTALL_EXAMPLES=OFF -DWERROR=OFF
  "$CMAKE" --build "$QPDF_BUILD" --target libqpdf --parallel 4
done
