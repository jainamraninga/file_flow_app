#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: tool/sample_android_process_memory.sh --emulator SERIAL --package ID [--seconds N] [--output CSV]

Samples Android dumpsys TOTAL PSS once per second while the named process is
running. These are observations, not a peak-memory measurement.
USAGE
}

serial=''
package_id=''
seconds=60
output=''
while (($#)); do
  case "$1" in
    --emulator) serial="${2:?missing emulator serial}"; shift 2 ;;
    --package) package_id="${2:?missing package ID}"; shift 2 ;;
    --seconds) seconds="${2:?missing duration}"; shift 2 ;;
    --output) output="${2:?missing output path}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 64 ;;
  esac
done

if [[ -z "$serial" || -z "$package_id" ]]; then
  usage >&2
  exit 64
fi
if [[ -z "$output" ]]; then
  output="${TMPDIR:-/tmp}/fileflow-memory-$(date +%Y%m%d-%H%M%S).csv"
fi
mkdir -p "$(dirname "$output")"
printf 'timestamp_utc,pid,total_pss_kb\n' >"$output"
end=$((SECONDS + seconds))
while ((SECONDS < end)); do
  pid="$(adb -s "$serial" shell pidof -s "$package_id" | tr -d '\r' || true)"
  if [[ -n "$pid" ]]; then
    pss="$(adb -s "$serial" shell dumpsys meminfo "$pid" |
      sed -nE 's/^[[:space:]]*TOTAL PSS:[[:space:]]*([0-9]+).*/\1/p' | head -n 1 | tr -d '\r')"
    if [[ -n "$pss" ]]; then
      timestamp="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
      printf '%s,%s,%s\n' "$timestamp" "$pid" "$pss" | tee -a "$output"
    fi
  fi
  sleep 1
done
printf '%s\n' "$output"
