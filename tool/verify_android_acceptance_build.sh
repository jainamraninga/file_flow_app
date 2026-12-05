#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: tool/verify_android_acceptance_build.sh --apk APK --flutter-build-number N --emulator SERIAL [--output JSON] [--package ID]

Installs the exact APK, checks APK and installed package identity, launches the
app, and writes a JSON evidence record. It records current network toggles but
does not change them.
USAGE
}

apk_path=''
flutter_build_number=''
emulator_serial=''
output_path=''
package_id='com.jaranis.fileflow'

while (($#)); do
  case "$1" in
    --apk) apk_path="${2:?missing APK path}"; shift 2 ;;
    --flutter-build-number) flutter_build_number="${2:?missing build number}"; shift 2 ;;
    --emulator) emulator_serial="${2:?missing emulator serial}"; shift 2 ;;
    --output) output_path="${2:?missing JSON output path}"; shift 2 ;;
    --package) package_id="${2:?missing package ID}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 64 ;;
  esac
done

if [[ -z "$apk_path" || -z "$flutter_build_number" || -z "$emulator_serial" ]]; then
  usage >&2
  exit 64
fi
if [[ ! -f "$apk_path" ]]; then
  echo "APK not found: $apk_path" >&2
  exit 66
fi

android_sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
aapt_bin="$(find "$android_sdk/build-tools" -type f -name aapt 2>/dev/null | sort -V | tail -n 1)"
if [[ -z "$aapt_bin" ]]; then
  echo "aapt was not found under $android_sdk/build-tools" >&2
  exit 69
fi
if [[ -z "$output_path" ]]; then
  output_path="${TMPDIR:-/tmp}/fileflow-android-acceptance-$(date +%Y%m%d-%H%M%S).json"
fi

apk_path="$(cd "$(dirname "$apk_path")" && pwd)/$(basename "$apk_path")"
adb -s "$emulator_serial" get-state | grep -qx device
emulator_abi="$(adb -s "$emulator_serial" shell getprop ro.product.cpu.abi | tr -d '\r')"
badging="$($aapt_bin dump badging "$apk_path")"
apk_package="$(printf '%s\n' "$badging" | sed -nE "s/^package: name='([^']+)'.*/\1/p" | head -n 1)"
apk_version_code="$(printf '%s\n' "$badging" | sed -nE "s/^package: .*versionCode='([^']+)'.*/\1/p" | head -n 1)"
apk_version_name="$(printf '%s\n' "$badging" | sed -nE "s/^package: .*versionName='([^']+)'.*/\1/p" | head -n 1)"
apk_abi="$(printf '%s\n' "$badging" | sed -nE "s/^native-code: '([^']+)'.*/\1/p" | head -n 1)"
if [[ "$apk_package" != "$package_id" ]]; then
  echo "APK package mismatch: expected $package_id, found $apk_package" >&2
  exit 65
fi
if [[ -z "$apk_version_code" || -z "$apk_version_name" || -z "$apk_abi" ]]; then
  echo "Could not identify version or ABI from the APK manifest." >&2
  exit 65
fi
if [[ " $apk_abi " != *" $emulator_abi "* ]]; then
  echo "APK ABI ($apk_abi) is incompatible with emulator ABI ($emulator_abi)." >&2
  exit 65
fi

apk_sha256="$(shasum -a 256 "$apk_path" | awk '{print $1}')"
apk_size="$(stat -f%z "$apk_path" 2>/dev/null || stat -c%s "$apk_path")"
source_commit="$(git rev-parse HEAD)"
if git diff --quiet && git diff --cached --quiet &&
  [[ -z "$(git ls-files --others --exclude-standard)" ]]; then
  source_dirty=false
else
  source_dirty=true
fi
source_diff_sha256="$(git diff HEAD | shasum -a 256 | awk '{print $1}')"
adb -s "$emulator_serial" install -r "$apk_path"
installed_dump="$(adb -s "$emulator_serial" shell dumpsys package "$package_id")"
installed_version_code="$(printf '%s\n' "$installed_dump" | sed -nE 's/.*versionCode=([0-9]+).*/\1/p' | head -n 1 | tr -d '\r')"
installed_version_name="$(printf '%s\n' "$installed_dump" | sed -nE "s/.*versionName=([^[:space:]]+).*/\1/p" | head -n 1 | tr -d '\r')"
if [[ "$installed_version_code" != "$apk_version_code" ]]; then
  echo "Installed versionCode $installed_version_code does not match APK $apk_version_code." >&2
  exit 65
fi
if ! adb -s "$emulator_serial" shell pm path "$package_id" | grep -q '^package:'; then
  echo "Installed package path is missing for $package_id." >&2
  exit 65
fi
adb -s "$emulator_serial" shell monkey -p "$package_id" 1 >/dev/null
sleep 2
app_pid="$(adb -s "$emulator_serial" shell pidof -s "$package_id" | tr -d '\r')"
if [[ -z "$app_pid" ]]; then
  echo "The app process was not running after launch." >&2
  exit 65
fi

api_level="$(adb -s "$emulator_serial" shell getprop ro.build.version.sdk | tr -d '\r')"
android_version="$(adb -s "$emulator_serial" shell getprop ro.build.version.release | tr -d '\r')"
airplane_mode="$(adb -s "$emulator_serial" shell settings get global airplane_mode_on | tr -d '\r')"
wifi_enabled="$(adb -s "$emulator_serial" shell settings get global wifi_on | tr -d '\r')"
mobile_data="$(adb -s "$emulator_serial" shell settings get global mobile_data | tr -d '\r')"

mkdir -p "$(dirname "$output_path")"
python3 - "$output_path" "$source_commit" "$source_dirty" "$source_diff_sha256" "$flutter_build_number" "$package_id" "$apk_version_code" "$apk_version_name" "$installed_version_code" "$installed_version_name" "$apk_path" "$apk_sha256" "$apk_size" "$apk_abi" "$emulator_serial" "$emulator_abi" "$api_level" "$android_version" "$airplane_mode" "$wifi_enabled" "$mobile_data" "$app_pid" <<'PY'
import json
import sys

(
    output, commit, dirty, diff_sha, flutter_build, package, apk_code, apk_name,
    installed_code, installed_name, apk, digest, size, apk_abi, emulator,
    device_abi, api, android, airplane, wifi, mobile, app_pid,
) = sys.argv[1:]
record = {
    "gitCommit": commit,
    "gitWorktreeDirty": dirty == "true",
    "gitDiffSha256": diff_sha,
    "flutterBuildNumber": flutter_build,
    "packageId": package,
    "apkManifest": {
        "versionCode": apk_code,
        "versionName": apk_name,
        "abi": apk_abi,
    },
    "installedPackage": {
        "versionCode": installed_code,
        "versionName": installed_name,
        "matchesApkVersionCode": installed_code == apk_code,
    },
    "apk": {
        "filename": apk.rsplit("/", 1)[-1],
        "path": apk,
        "sha256": digest,
        "sizeBytes": int(size),
    },
    "emulator": {
        "serial": emulator,
        "abi": device_abi,
        "apiLevel": int(api),
        "androidVersion": android,
    },
    "networkState": {
        "airplaneMode": airplane,
        "wifiEnabled": wifi,
        "mobileDataEnabled": mobile,
        "note": "State sampled after install; this script does not alter connectivity.",
    },
    "installedAndLaunched": True,
    "appPidAtLaunch": int(app_pid),
}
with open(output, "w", encoding="utf-8") as f:
    json.dump(record, f, indent=2, sort_keys=True)
    f.write("\n")
print(output)
PY
