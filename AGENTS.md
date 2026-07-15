# Agent Notes

This workspace is for repeatable web/mobile media optimization.

## Working Rules

- Preserve source assets in `originals/`.
- Put generated outputs under `optimized/` unless the user asks otherwise.
- Prefer reusable scripts in `scripts/` over one-off terminal commands.
- Update `README.md` when adding or changing workflows, scripts, or generated deliverables.
- Use `ffprobe` before optimizing video so codec, duration, dimensions, frame rate, bitrate, and audio streams are known.
- For muted inline autoplay video, remove audio with `-an`, preserve aspect ratio, use H.264 MP4 with `yuv420p`, and include `-movflags +faststart`. Also save a WebP of the first frame from the encoded MP4 so the poster matches the video dimensions exactly.

## Current Scripts

- `scripts/optimize-image-web.sh INPUT [OUTPUT] [--width WIDTH]`: converts PNG or JPEG to WebP for web delivery. Accepts a file or directory (batch). Preserves PNG transparency. Optional width downscales without upscaling. Logs per-file and batch savings. Writes to `optimized/`.
- `scripts/optimize-video-autoplay.sh INPUT [OUTPUT]`: creates a muted H.264 MP4 for inline autoplay plus a first-frame WebP poster. Defaults to a 720px maximum width and writes web-friendly `*.web-autoplay-<MAX_WIDTH>.mp4` / `.webp` names under `optimized/`.
