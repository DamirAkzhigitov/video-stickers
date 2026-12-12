#!/usr/bin/env bash
# Encode a source video to a Telegram video sticker (.webm VP9).
# Usage: scripts/encode.sh <input> <output.webm> [--start SECONDS]
set -euo pipefail

MAX_DURATION="2.90"
MAX_BYTES=$((256 * 1024))
MAX_SIDE=512
FPS=24
CRF_STEPS=(24 28 32 36 40 44 48 52 56 63)

if [[ $# -lt 2 ]]; then
  echo "Usage: $0 <input> <output.webm> [--start SECONDS]" >&2
  exit 1
fi

IN="$1"
OUT="$2"
START=""
shift 2
while [[ $# -gt 0 ]]; do
  case "$1" in
    --start)
      START="$2"
      shift 2
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 1
      ;;
  esac
done

if [[ ! -f "$IN" ]]; then
  echo "Input not found: $IN" >&2
  exit 1
fi

mkdir -p "$(dirname "$OUT")"

# Longer than the cap: keep the ending unless --start was passed.
if [[ -z "$START" ]]; then
  duration=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$IN")
  START=$(awk -v d="$duration" -v m="$MAX_DURATION" 'BEGIN {
    if (d > m + 0.001) printf "%.3f", d - m
  }')
  if [[ -n "$START" ]]; then
    echo "Keeping the ending: start ${START}s (source ${duration}s)"
  fi
fi

# Bash 3.2 (macOS) errors on an empty array under set -u, so only add -ss when set.
SEEK=()
if [[ -n "$START" ]]; then
  SEEK=(-ss "$START")
fi

SCALE="scale='if(gte(iw,ih),${MAX_SIDE},-2)':'if(gte(ih,iw),${MAX_SIDE},-2)'"
VF="${SCALE},fps=${FPS},format=yuva420p"

echo "Encoding $IN -> $OUT"

# GNU stat -c is absent on macOS; wc -c is the same byte count on both.
file_bytes() {
  wc -c < "$1" | tr -d '[:space:]'
}

last_size=0
for crf in "${CRF_STEPS[@]}"; do
  echo "  pass CRF ${crf}..."
  # ${SEEK[@]+...} expands to nothing when --start was omitted (bash 3.2 + set -u).
  ffmpeg -y -hide_banner -loglevel error \
    ${SEEK[@]+"${SEEK[@]}"} \
    -i "$IN" \
    -t "$MAX_DURATION" \
    -an \
    -vf "$VF" \
    -c:v libvpx-vp9 \
    -pix_fmt yuva420p \
    -deadline good \
    -cpu-used 2 \
    -row-mt 1 \
    -auto-alt-ref 0 \
    -lag-in-frames 0 \
    -b:v 0 -crf "$crf" \
    "$OUT"

  last_size=$(file_bytes "$OUT")
  echo "    size ${last_size} bytes (limit ${MAX_BYTES})"
  if (( last_size <= MAX_BYTES )); then
    echo "OK  ${OUT}  CRF=${crf}  ${last_size} bytes"
    exit 0
  fi
done

echo "FAILED  ${OUT} still ${last_size} bytes after CRF 63 (limit ${MAX_BYTES})" >&2
exit 1
