<p align="center">
  <img src="macosx/minibreak.icon/Assets/minibrake.png" alt="minibreak app icon" width="128" height="128">
</p>

# minibreak

**minibreak** is a minimal, macOS-only video transcoder built on [HandBrake](https://handbrake.fr).

It keeps HandBrake's encoding core — libhb, x264, x265, SVT-AV1, FFmpeg and friends — but replaces the full desktop application with a single, focused window. The goal is simple: open a video, pick a codec and quality, optionally adjust audio or subtitles, and encode without digging through presets or tabs.

This is a personal fork and is not affiliated with the HandBrake project.

<p align="center">
  <img src="docs/minibreak-ui.png" alt="minibreak main window" width="900">
</p>

## What it does

- **One-page macOS interface** — source, codec, quality, format, audio, subtitles, trim, preview and queue all in one window.
- **Source-sized output by default** — no automatic 1080p downscale, no automatic crop, no upscaling. The output keeps the source resolution and aspect ratio.
- **Codec and quality** — H.264 and H.265, including VideoToolbox hardware encoders where available, with AV1 support where the build enables it. A single quality slider and a live size estimate replace the old encoder settings.
- **Frame-accurate preview** — a Photos-style In/Out timeline with frame and time readouts.
- **Queue as a sidebar** — pending, running and completed jobs live in a right-hand pane instead of a separate window.
- **Format picker** — MP4, MKV, WebM and MOV.
- **Audio editor** — source track, encoder or passthrough, mixdown, bitrate or quality.
- **Subtitle editor** — source tracks, burn-in, forced and default flags, plus external subtitle import.
- **More popover** — Web Optimized (MP4), auto crop black bars, deinterlace (Decomb/Yadif/Bwdif), rotation and horizontal flip.
- **Automatic naming and destination** — the output name follows the source and container, with a destination picker.

## What was removed

minibreak deliberately drops most of HandBrake's surface area:

- GTK, Windows and CLI frontends
- The preset browser, preset editor and preset sidebar
- Tabs for Summary, Dimensions, Filters, Audio, Subtitles, Chapters and Video
- The separate Queue window
- Chapter-title editing, advanced encoder options and bitrate/multi-pass controls
- Non-macOS build targets and packaging

One internal default preset still supplies sensible container, audio and subtitle defaults.

## Building

You need the usual HandBrake macOS build dependencies and Xcode command-line tools.

```sh
./configure
cd build
make -j"$(sysctl -n hw.ncpu)"
```

The app is built at:

```text
build/xroot/minibreak.app
```

To produce a disk image:

```sh
cd build
make pkg.create
```

## Relationship to HandBrake

minibreak is a fork of [HandBrake](https://github.com/HandBrake/HandBrake), licensed under the [GNU General Public License Version 2](LICENSE). The encoding engine and much of the macOS code come from HandBrake and its contributors.

## Special thanks

To the HandBrake team and to the projects it builds on, including FFmpeg, x264, x265, SVT-AV1, libdav1d and many others.

App icon artwork: `minibrake.png`.
