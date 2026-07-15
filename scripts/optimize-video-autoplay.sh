#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage:
  scripts/optimize-video-autoplay.sh INPUT [OUTPUT]

Creates an H.264 MP4 intended for muted inline autoplay on web and mobile:
  - removes audio and subtitle/data streams
  - keeps the original aspect ratio
  - downscales to MAX_WIDTH without upscaling smaller sources
  - writes yuv420p video with fast-start metadata
  - saves a WebP of the first frame from the encoded MP4 (exact same dimensions)
  - default output uses a web-friendly kebab-case name ending in .web-autoplay-<MAX_WIDTH>.mp4

Requires ffmpeg, ffprobe, and cwebp.

Optional environment variables:
  MAX_WIDTH=720
  CRF=28
  PRESET=slow
  MAXRATE=2200k
  BUFSIZE=4400k
  WEBP_QUALITY=82
  WEBP_METHOD=6
USAGE
}

web_friendly_name() {
  # Lowercase, collapse non-alnum runs to hyphens, trim leading/trailing hyphens.
  printf '%s' "$1" \
    | tr '[:upper:]' '[:lower:]' \
    | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//'
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

if [[ $# -lt 1 || $# -gt 2 ]]; then
  usage >&2
  exit 2
fi

input=$1
output=${2:-}
max_width=${MAX_WIDTH:-720}
crf=${CRF:-28}
preset=${PRESET:-slow}
maxrate=${MAXRATE:-2200k}
bufsize=${BUFSIZE:-4400k}
webp_quality=${WEBP_QUALITY:-82}
webp_method=${WEBP_METHOD:-6}

if ! command -v ffmpeg >/dev/null 2>&1; then
  echo "ffmpeg is required but was not found in PATH." >&2
  exit 1
fi

if ! command -v ffprobe >/dev/null 2>&1; then
  echo "ffprobe is required but was not found in PATH." >&2
  exit 1
fi

if ! command -v cwebp >/dev/null 2>&1; then
  echo "cwebp is required but was not found in PATH. Install with: brew install webp" >&2
  exit 1
fi

if [[ ! -f "$input" ]]; then
  echo "Input file not found: $input" >&2
  exit 1
fi

if [[ -z "$output" ]]; then
  filename=$(basename "$input")
  stem=${filename%.*}
  friendly=$(web_friendly_name "$stem")
  if [[ -z "$friendly" ]]; then
    friendly="video"
  fi
  output="optimized/${friendly}.web-autoplay-${max_width}.mp4"
fi

poster=${output%.*}.webp
scale_filter="scale='trunc(min(${max_width}\,iw)/2)*2':-2:flags=lanczos,setsar=1"

mkdir -p "$(dirname "$output")"

ffmpeg -hide_banner -y \
  -i "$input" \
  -map 0:v:0 \
  -an -sn -dn \
  -vf "$scale_filter" \
  -c:v libx264 \
  -preset "$preset" \
  -crf "$crf" \
  -maxrate "$maxrate" \
  -bufsize "$bufsize" \
  -profile:v main \
  -level 3.1 \
  -pix_fmt yuv420p \
  -movflags +faststart \
  -tag:v avc1 \
  "$output"

frame_png=$(mktemp "${TMPDIR:-/tmp}/video-poster.XXXXXX.png")
cleanup() {
  rm -f "$frame_png"
}
trap cleanup EXIT

ffmpeg -hide_banner -y \
  -i "$output" \
  -frames:v 1 \
  -update 1 \
  "$frame_png"

cwebp -q "$webp_quality" -m "$webp_method" -mt -quiet "$frame_png" -o "$poster"

echo
echo "Created: $output"
ffprobe -v error \
  -select_streams v:0 \
  -show_entries stream=codec_name,profile,width,height,pix_fmt,avg_frame_rate,bit_rate:format=duration,size,bit_rate \
  -of default=noprint_wrappers=1 \
  "$output"

echo
echo "Created: $poster"
ffprobe -v error \
  -select_streams v:0 \
  -show_entries stream=codec_name,width,height,pix_fmt:format=size \
  -of default=noprint_wrappers=1 \
  "$poster"
