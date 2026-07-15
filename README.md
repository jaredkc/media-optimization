# Media Optimization

Reusable workspace for preparing source media for web and mobile delivery.

## Directory Layout

- `originals/` stores original image and video assets.
- `optimized/` stores generated web/mobile-ready assets.
- `scripts/` stores reusable optimization commands.

Keep originals unchanged. Write generated files into `optimized/` unless a task specifically calls for a different destination.

## Images: WebP for Web

Use `scripts/optimize-image-web.sh` to convert PNG (including transparency) or JPEG sources to WebP.

```bash
scripts/optimize-image-web.sh "originals/hero.png"
scripts/optimize-image-web.sh "originals/photo.jpg" --width 1200
scripts/optimize-image-web.sh originals/ --width 1200
```

Pass a file to optimize one image, or a directory to batch-convert every PNG/JPEG in that folder. The script writes to `optimized/` by default, preserves PNG alpha channels, only downscales when `--width` is set (smaller sources are not upscaled), and logs byte savings for each file plus a batch total.

Default settings:

- `QUALITY=82`
- `ALPHA_QUALITY=80`
- `METHOD=6`

Requires `cwebp` from libwebp (`brew install webp`). If `ffprobe` is available, source and output dimensions are shown after conversion.

Override settings per run when needed:

```bash
QUALITY=85 WIDTH=1600 scripts/optimize-image-web.sh "originals/banner.png" "optimized/banner.webp"
```

## Video: Muted Inline Autoplay

Use `scripts/optimize-video-autoplay.sh` for MP4 assets that will autoplay inline without sound.

```bash
scripts/optimize-video-autoplay.sh "originals/product-demo.mp4"
```

The script creates an H.264 MP4 with audio removed, `yuv420p` pixels, preserved aspect ratio, no upscaling, and fast-start metadata for better progressive playback. It also writes a WebP poster of the first frame from the encoded MP4 so it matches the video dimensions exactly. When no output path is given, it writes a web-friendly filename under `optimized/` (lowercase kebab-case) and appends `MAX_WIDTH`, for example `product-demo.web-autoplay-720.mp4` plus `.webp`.

Default settings:

- `MAX_WIDTH=720`
- `CRF=28`
- `PRESET=slow`
- `MAXRATE=2200k`
- `BUFSIZE=4400k`
- `WEBP_QUALITY=82`
- `WEBP_METHOD=6`

Override those settings per run when needed:

```bash
CRF=26 MAX_WIDTH=900 scripts/optimize-video-autoplay.sh "originals/product-demo.mp4" "optimized/product-demo.web-autoplay-900.mp4"
```
