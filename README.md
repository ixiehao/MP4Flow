# MP4Flow

[English](README.md) · [简体中文](docs/readme/README.zh-CN.md) · [Français](docs/readme/README.fr.md) · [Русский](docs/readme/README.ru.md) · [Español](docs/readme/README.es.md) · [日本語](docs/readme/README.ja.md) · [한국어](docs/readme/README.ko.md)

<p align="center"><img src="docs/promotion/mp4flow-overview-en.webp" width="790" alt="MP4Flow — Convert videos to MP4, trim, crop and merge clips."></p>

**A lightweight, easy-to-use macOS video editor and converter.** Free, open source and local. Optional compatibility playback can be installed on demand. Video conversion may still require locally installed FFmpeg and ffprobe.

[**Download for Mac**](https://github.com/ixiehao/MP4Flow/releases/latest) · [Website](https://ixiehao.github.io/MP4Flow/) · [Report an issue](https://github.com/ixiehao/MP4Flow/issues/new/choose)

**Requires:** macOS 13+ · Apple silicon or Intel · FFmpeg and ffprobe (installation below).

<img src="website/assets/screens/mp4flow-v150-queue-en-1120.webp" alt="MP4Flow in English with Tears of Steel excerpts in the conversion queue" width="790" />

## What you can do

| Feature | Use it to… |
| --- | --- |
| **Smart Convert** | Convert one video or a whole batch. Copy compatible video without re-encoding; use hardware acceleration when available. |
| **Merge Clips** | Join unedited clips in queue order. Merge directly when compatible, or use Compatible Merge to match formats. |
| **Export Settings** | Set a target size, choose audio tracks, and keep or burn text subtitles. |
| **Queue Recovery** | Keep your queue and settings between launches. Restart unfinished tasks when you’re ready. |
| **Trim** | Open **Trim → Multiple Segments**. Split a video at several points. Preview, remove or restore each segment, then export the kept segments as one MP4. Use the mouse wheel or trackpad over the video preview to seek. Hold Option to fine-tune. |
| **Crop** | Drag the frame or enter dimensions to remove unwanted edges. |
| **Rotate** | Turn video by 90° or 180° while keeping its proportions. |
| **Aspect Correction** | Fix stretched video with live preview, presets and custom ratios. |
| **Brighten Video** | Adjust brightness and gently lift shadows. Preview the result as you edit. |
| **Light Denoise** | Reduce visible grain in dark scenes. Enable a light touch of noise reduction when needed. |

[NextFramePlayer](https://github.com/ixiehao/NextFramePlayer) is a native macOS video player designed for frame-accurate browsing. Its NextFramePlayerKit 0.3.1 powers MP4Flow’s trim preview.

In the queue, open **Edit Video** to crop or fix proportions. Use **Image Adjustments** for brightness and denoise. Click **Apply**, then **Start** to export.

Image adjustments require re-encoding and do not support HDR. Light denoise is off by default and may slightly soften detail.

You can also change output resolution. All video processing stays on your Mac.

## Download and install

1. **Install the app.** [latest release](https://github.com/ixiehao/MP4Flow/releases/latest). Choose the DMG for your Mac, open it, and drag the app to Applications. Both apps are Developer ID signed and Apple-notarized. Intel was tested under Rosetta; native Intel hardware and older supported macOS versions await verification.

The optional compatibility backend uses FFmpeg and libmpv under LGPL 2.1 or later. License texts and local replacement instructions are included in each app; complete corresponding source, patches and build tools are available separately from the same release. [Corresponding source and build tools](https://github.com/ixiehao/MP4Flow/releases/latest).

Install the optional compatibility engine from the Help menu or the trim editor when needed.

2. **Set up FFmpeg and ffprobe.** Open MP4Flow and choose “Help → Check Dependencies…” from the menu bar.

   - **Already have Homebrew?** If the tools are missing, click “Install dependencies”.
   - **No Homebrew?** Follow the official installation instructions and complete any “Next steps”. Then return to MP4Flow and click “Install dependencies”. [Open Homebrew](https://brew.sh/)

   MP4Flow checks FFmpeg and ffprobe again automatically. If both are ready, you can start converting. [Homebrew system requirements](https://docs.brew.sh/Installation#macos-requirements)

3. **Convert your first video.** Open MP4Flow, add a video, keep **Smart Convert** selected, choose quality, and click **Start**.

By default, results go beside the original file, without overwriting existing files. Use **Open Folder** to find them. Switch the app language from **Language** in the Mac menu bar, or choose **Follow System**.

## Feature previews

| **Trim** | **Crop** |
| :---: | :---: |
| <img src="website/assets/screens/mp4flow-v162-trim-en-840.webp" alt="Trim — MP4Flow · Tears of Steel" width="405" /> | <img src="website/assets/screens/mp4flow-v150-crop-en-840.webp" alt="Crop — MP4Flow · Tears of Steel" width="405" /> |
| **Aspect Correction** | **Brightness & denoise** |
| <img src="website/assets/screens/mp4flow-v150-aspect-en-840.webp" alt="Aspect Correction — MP4Flow · Tears of Steel" width="405" /> | <img src="website/assets/screens/mp4flow-v150-adjust-en-840.webp" alt="Brightness &amp; denoise — MP4Flow · Tears of Steel" width="405" /> |

**Export Settings**

<img src="website/assets/screens/mp4flow-v161-export-en-960.webp" alt="Export Settings — MP4Flow" width="620" />

Demo footage: [Tears of Steel](https://mango.blender.org/) · (CC) Blender Foundation | mango.blender.org · [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). Edited excerpts; cropped and resized screenshots. [Media credits](docs/MEDIA-CREDITS.md).

## Need help?

- **FFmpeg or ffprobe missing?** After installation, open **Environment Check → Recheck**. MP4Flow does not bundle these tools.
- Developer ID signed and Apple-notarized.
- **A conversion failed?** Try **Retry Failed**. For an editing or enhancement failure, try **Smart Convert** first, then add the new MP4 and retry. Still stuck? [Report the error](https://github.com/ixiehao/MP4Flow/issues/new/choose) with your macOS and app versions; keep private videos private.

## Before you convert

MP4Flow skips cover art and keeps the first actual video with all audio tracks by default. In **Export Settings**, choose audio and a text-subtitle track, or set a target size. Size is an estimate; compression may reduce quality. Container metadata and chapter bookmarks are removed by default; the same panel can keep them when you need the title, author, or chapter marks.

Burning text subtitles needs FFmpeg with libass, such as `brew install ffmpeg-full`. Subtitles are omitted unless selected. Queue records and settings stay on your Mac; unfinished tasks restart only when you click **Start**.

<details>
<summary>Optional: Smart Enhance Upscale</summary>

Experimental enhancement requires Apple silicon, macOS 27+, and a scale supported by Apple’s VideoToolbox. It cannot be combined with crop, rotation, aspect correction or image adjustments. macOS may download a system model on first use. Ordinary resizing changes dimensions without restoring missing detail.

</details>

## Open source

By [ixiehao](https://github.com/ixiehao) · [MIT License](LICENSE). Uses native macOS fonts and [Tabler Icons Outline](https://github.com/tabler/tabler-icons) ([MIT notice](AppResources/ASSET_NOTICES.md)). FFmpeg is installed separately; its license depends on the build.

[Build from source](docs/DEVELOPMENT.md) · [Contribute](docs/CONTRIBUTING.md) · [Privacy](docs/legal/PRIVACY.md) · [Third-party notices](docs/legal/NOTICE.md)
