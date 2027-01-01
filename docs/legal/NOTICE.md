# Notices

## FFmpeg

For video conversion, MP4Flow invokes an FFmpeg installation supplied by the user. The conversion executable is installed separately. The licence of a user-installed FFmpeg build may be LGPL, GPL, or another combination depending on how it was built; the MP4Flow MIT licence does not licence FFmpeg. Review the terms and notices that accompany the FFmpeg build you install.

## MediaPlayback

MP4Flow uses MediaPlayback for video navigation. Its MIT license is included in the app's Licenses and Acknowledgements and in [the source](../../Vendor/MediaPlayback/LICENSE).

## Tabler Icons Outline

MP4Flow includes a selected subset of Tabler Icons Outline SVGs in the app and
website (`website/assets/tabler-icons.svg`) from
[`tabler/tabler-icons` v3.49.0](https://github.com/tabler/tabler-icons/tree/v3.49.0),
licensed under the MIT License. The bundled source files and the complete
attribution are in [AppResources/ASSET_NOTICES.md](../../AppResources/ASSET_NOTICES.md).

## Media rights and brands

The current public screenshots and social card include *Tears of Steel*
(2012): **(CC) Blender Foundation | [mango.blender.org](https://mango.blender.org/)**,
under [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). Film excerpts
were edited for demonstration; screenshots were cropped and resized.
See [media credits and capture provenance](../MEDIA-CREDITS.md).

You are responsible for having the rights and permissions needed to convert, edit, merge, store, or share media with MP4Flow. MP4Flow does not grant rights in third-party video, audio, subtitles, trademarks, or other content.

Names such as Apple, macOS, Homebrew, FFmpeg, and GitHub may be trademarks of their respective owners. Their use here is descriptive only and does not imply affiliation, sponsorship, or endorsement.

## Acknowledgements and optional compatibility backend

Thanks to Paweł Kuna and Tabler Icons, MediaPlayback, FFmpeg and mpv contributors. The optional playback engine contains dynamically linked FFmpeg and libmpv under LGPL 2.1 or later. It is available separately from the native app, with complete corresponding source and build tools from the [same MP4Flow release](https://github.com/ixiehao/MP4Flow/releases/latest). Licenses and replacement instructions are available offline. The 32 bundled MP4Flow Tabler outline SVGs were byte-identical to both v3.49.0 and v3.57.0.
