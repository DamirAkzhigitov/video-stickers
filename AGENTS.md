# AGENTS.md

Instructions for coding agents in this repository.

## What this is

A local pipeline that turns short source clips into Telegram video stickers (VP9 `.webm`). Upload is manual through [@Stickers](https://t.me/Stickers). There is no app server, package manager, or test suite.

`README.md` and `scripts/` describe the current pipeline. `PLAN.md` is the original plan and is partly stale: the first sticker, `smug`, is already encoded and uploaded.

## Layout

- `source/` — masters (`mp4`, `mov`, …). Short names, no spaces (`wave.mp4`).
- `dist/` — finished `.webm` stickers only.
- `scripts/encode.sh` — source to VP9 webm. Retries CRF until the file is ≤ 256 KB.
- `scripts/validate.sh` — ffprobe checks against Telegram’s limits. A sticker is not done until this passes.
- `.preview/` — ffmpeg frame dumps for inspection. Gitignored.

## Telegram limits

A file that misses any of these is rejected on upload.

- Container `.webm`, codec **VP9** (`libvpx-vp9`). Never VP8.
- No audio.
- One side **exactly 512 px**, the other **≤ 512**.
- Duration **≤ 3 s**. The encoder caps at **2.90 s**. Frame rate **≤ 30**. The encoder uses **24 fps**.
- File size **≤ 256 KB** (262144 bytes).
- WebM tag `alpha_mode=1`, produced by `-pix_fmt yuva420p` and `-auto-alt-ref 0`.
- Motion should loop: the last frame should meet the first.

`ffprobe` often reports `pix_fmt=yuv420p` even when alpha is present. Trust `alpha_mode`, not `pix_fmt`.

## Add or replace a sticker

1. Put the master in `source/` with a short name and no spaces.
2. If the clip is longer than 2.90 s, `encode.sh` keeps the ending (start = duration − 2.90). Pass `--start` only to override that. Do not speed the clip up to squeeze it under 3 s.
3. Encode, then validate. Do not dump preview frames first:

```bash
scripts/encode.sh source/wave.mp4 dist/wave.webm
# optional window: scripts/encode.sh source/wave.mp4 dist/wave.webm --start 1.20
scripts/validate.sh dist/wave.webm
```

4. Leave upload to the user. They send the `.webm` to @Stickers (`/newvideo` for a new pack, or into the existing video pack).

`encode.sh` scales the long side to 512 (other side even and ≤ 512), strips audio, forces VP9 with alpha, and walks CRF 24, 28, 32, 36, 40, 44, 48, 52, 56, 63 until the file is ≤ 256 KB. If CRF 63 is still too big, the script exits 1. Shorten the clip or simplify the picture. Do not raise the byte limit.

## Encoder flags that must stay

- `-an` — no audio
- `-t 2.90` — stay under the 3 s reject line
- `-pix_fmt yuva420p`, `-auto-alt-ref 0`, `-lag-in-frames 0` — keep `alpha_mode=1`
- `-b:v 0` with rising CRF — size budget
- `fps=24` — under the 30 fps cap and smaller files

A change to encode settings is incomplete until `scripts/validate.sh` passes on the output.

Scripts use `bash` with `set -euo pipefail` and GNU `stat -c%s`. On macOS, `stat -c` fails; use a GNU userland or adapt `stat` before running them here. `ffmpeg` and `ffprobe` must be built with `libvpx-vp9`.

## Out of scope

- Custom emoji (100×100)
- Animated `.tgs` / Lottie stickers
- Mask stickers
- Bot API or any automatic upload
- Solid-color padding (that bakes in an opaque background). Keep the background transparent.

## Repo hygiene

- Do not commit `.preview/`, `.idea/`, or `.DS_Store`.
- Keep `dist/` to finished `.webm` files. Prefer a trimmed master over committing a huge raw capture.
- When a sticker’s window, CRF, or dimensions change, update `README.md` if it documents that file.
