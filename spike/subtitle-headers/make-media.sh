#!/usr/bin/env bash
# Makes the synthetic clip (a test pattern and a tone, 8 s, H.264 + AAC in MPEG-TS segments) under media/. Nothing real is in it.
set -euo pipefail
cd "$(dirname "$0")"
rm -rf media && mkdir -p media/clip
ffmpeg -loglevel error -y \
  -f lavfi -i testsrc2=size=640x360:rate=24 -f lavfi -i sine=frequency=440:sample_rate=48000 -t 8 \
  -c:v libx264 -pix_fmt yuv420p -profile:v main -level 3.1 -g 48 -keyint_min 48 -sc_threshold 0 \
  -c:a aac -ac 2 -b:a 96k \
  -f hls -hls_time 2 -hls_playlist_type vod -hls_segment_filename media/clip/seg%d.ts media/clip/index.m3u8
ls media/clip
