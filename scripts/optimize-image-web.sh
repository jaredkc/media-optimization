#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage:
  scripts/optimize-image-web.sh INPUT [OUTPUT] [--width WIDTH]

Converts PNG (with transparency) or JPEG images to WebP for web delivery:
  - pass a file to optimize one image
  - pass a directory to optimize all PNG/JPEG files in that directory
  - preserves PNG alpha channels
  - optionally downscales to a maximum width without upscaling smaller sources
  - keeps aspect ratio when resizing

Optional flags:
  -w, --width WIDTH   Maximum output width in pixels (no resize if omitted)

Optional environment variables:
  WIDTH=              Same as --width
  QUALITY=82          WebP quality (0-100; 80-85 balances size and sharpness)
  ALPHA_QUALITY=80    Alpha channel quality for transparent PNGs
  METHOD=6            cwebp compression effort (0-6; higher is slower and smaller)
USAGE
}

format_bytes() {
  local bytes=$1
  if command -v numfmt >/dev/null 2>&1; then
    numfmt --grouping "$bytes"
  else
    printf "%'d" "$bytes" 2>/dev/null || printf "%d" "$bytes"
  fi
}

file_size() {
  wc -c <"$1" | tr -d ' '
}

is_supported_image() {
  local extension
  extension=${1##*.}
  extension=$(printf '%s' "$extension" | tr '[:upper:]' '[:lower:]')
  case "$extension" in
    png|jpg|jpeg) return 0 ;;
    *) return 1 ;;
  esac
}

optimize_one() {
  local input=$1
  local output=$2
  local width=$3
  local quality=$4
  local alpha_quality=$5
  local method=$6

  local extension=${input##*.}
  extension=$(printf '%s' "$extension" | tr '[:upper:]' '[:lower:]')

  mkdir -p "$(dirname "$output")"

  local source_width=""
  local source_height=""
  if command -v ffprobe >/dev/null 2>&1; then
    IFS=',' read -r source_width source_height < <(
      ffprobe -v error \
        -select_streams v:0 \
        -show_entries stream=width,height \
        -of csv=p=0:s=, \
        "$input"
    )
  fi

  local cwebp_args=(
    -q "$quality"
    -m "$method"
    -mt
    -quiet
  )

  if [[ "$extension" == "png" ]]; then
    cwebp_args+=(-alpha_q "$alpha_quality")
  fi

  local resize_width=""
  if [[ -n "$width" && -n "$source_width" && "$source_width" -gt "$width" ]]; then
    resize_width=$width
  elif [[ -n "$width" && -z "$source_width" ]]; then
    resize_width=$width
  fi

  if [[ -n "$resize_width" ]]; then
    cwebp_args+=(-resize "$resize_width" 0)
  fi

  local source_bytes
  source_bytes=$(file_size "$input")

  cwebp "${cwebp_args[@]}" "$input" -o "$output"

  local output_bytes
  output_bytes=$(file_size "$output")
  local saved=$((source_bytes - output_bytes))
  local percent
  percent=$(awk -v saved="$saved" -v source="$source_bytes" 'BEGIN {
    if (source > 0) {
      printf "%.1f", (saved / source) * 100
    } else {
      print "0.0"
    }
  }')

  local dimensions=""
  if [[ -n "$source_width" && -n "$source_height" ]]; then
    dimensions=" (${source_width}x${source_height})"
  fi

  printf '%s\n' "$(basename "$input")${dimensions}"
  printf '  source: %s bytes\n' "$(format_bytes "$source_bytes")"
  printf '  output: %s bytes -> %s\n' "$(format_bytes "$output_bytes")" "$output"
  printf '  saved:  %s bytes (%s%%)\n' "$(format_bytes "$saved")" "$percent"

  BATCH_SOURCE_BYTES=$((BATCH_SOURCE_BYTES + source_bytes))
  BATCH_OUTPUT_BYTES=$((BATCH_OUTPUT_BYTES + output_bytes))
  BATCH_FILE_COUNT=$((BATCH_FILE_COUNT + 1))
}

width=""
positional=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    -w|--width)
      if [[ $# -lt 2 ]]; then
        echo "Missing value for $1." >&2
        usage >&2
        exit 2
      fi
      width=$2
      shift 2
      ;;
    --)
      shift
      positional+=("$@")
      break
      ;;
    -*)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
    *)
      positional+=("$1")
      shift
      ;;
  esac
done

if [[ ${#positional[@]} -lt 1 || ${#positional[@]} -gt 2 ]]; then
  usage >&2
  exit 2
fi

input=${positional[0]}
output=${positional[1]:-}
width=${width:-${WIDTH:-}}
quality=${QUALITY:-82}
alpha_quality=${ALPHA_QUALITY:-80}
method=${METHOD:-6}

if ! command -v cwebp >/dev/null 2>&1; then
  echo "cwebp is required but was not found in PATH." >&2
  echo "Install libwebp (for example: brew install webp)." >&2
  exit 1
fi

if [[ -n "$width" && ! "$width" =~ ^[1-9][0-9]*$ ]]; then
  echo "Width must be a positive integer: $width" >&2
  exit 1
fi

BATCH_SOURCE_BYTES=0
BATCH_OUTPUT_BYTES=0
BATCH_FILE_COUNT=0

if [[ -d "$input" ]]; then
  output_dir=${output:-optimized}
  mkdir -p "$output_dir"

  files=()
  while IFS= read -r file; do
    files+=("$file")
  done < <(
    find "$input" -maxdepth 1 -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' \) | sort
  )

  if [[ ${#files[@]} -eq 0 ]]; then
    echo "No PNG or JPEG files found in: $input" >&2
    exit 1
  fi

  echo "Optimizing ${#files[@]} images from $input -> $output_dir"
  if [[ -n "$width" ]]; then
    echo "Max width: ${width}px"
  fi
  echo

  for file in "${files[@]}"; do
    filename=$(basename "$file")
    stem=${filename%.*}
    optimize_one "$file" "${output_dir%/}/${stem}.webp" "$width" "$quality" "$alpha_quality" "$method"
    echo
  done

  if [[ "$BATCH_FILE_COUNT" -gt 0 ]]; then
    total_saved=$((BATCH_SOURCE_BYTES - BATCH_OUTPUT_BYTES))
    total_percent=$(awk -v saved="$total_saved" -v source="$BATCH_SOURCE_BYTES" 'BEGIN {
      if (source > 0) {
        printf "%.1f", (saved / source) * 100
      } else {
        print "0.0"
      }
    }')
    echo "Batch total: ${BATCH_FILE_COUNT} files"
    printf '  source: %s bytes\n' "$(format_bytes "$BATCH_SOURCE_BYTES")"
    printf '  output: %s bytes\n' "$(format_bytes "$BATCH_OUTPUT_BYTES")"
    printf '  saved:  %s bytes (%s%%)\n' "$(format_bytes "$total_saved")" "$total_percent"
  fi
elif [[ -f "$input" ]]; then
  if ! is_supported_image "$input"; then
    extension=${input##*.}
    echo "Unsupported input type: .$extension (expected .png, .jpg, or .jpeg)" >&2
    exit 1
  fi

  if [[ -z "$output" ]]; then
    filename=$(basename "$input")
    stem=${filename%.*}
    output="optimized/${stem}.webp"
  fi

  optimize_one "$input" "$output" "$width" "$quality" "$alpha_quality" "$method"
else
  echo "Input not found: $input" >&2
  exit 1
fi
