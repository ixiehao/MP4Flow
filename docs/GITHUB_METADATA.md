# GitHub metadata and discovery

Keep these settings in sync with the repository's **About** panel. They are part
of the product's public download path, not optional decoration.

**Description:** `MP4Flow — Free, open-source macOS video converter to MP4. Process locally: convert, trim, crop, rotate, and merge. No upload. ローカル処理。`

**Homepage:** <https://ixiehao.github.io/MP4Flow/>

**Topics:** `macos`, `macos-app`, `apple-silicon`, `swift`, `swiftui`, `ffmpeg`, `video-converter`, `video-transcoder`, `video-editing`, `video-processing`, `mp4`, `h264`, `hevc`, `videotoolbox`, `local-first`, `privacy`, `open-source`, `chinese`, `japanese`

## Public project surfaces

- Keep the README's first screen focused on the value proposition, latest
  release, system requirement, and official download path.
- Keep the seven READMEs equivalent in scope: [English](../README.md),
  [Chinese](readme/README.zh-CN.md), [French](readme/README.fr.md), [Russian](readme/README.ru.md),
  [Spanish](readme/README.es.md), [Japanese](readme/README.ja.md) and [Korean](readme/README.ko.md).
  Use the same language navigation and concise order: features, installation,
  help, conversion notes and licensing. Match button names to the App catalogs.
- Use the matching real, localized app capture from `website/assets/` in each
  README's expandable screenshot section, leaving installation easy to find.
  When screenshots change, update the website and affected README references
  together; keep the social card based on the English
  capture.
- Link the latest release rather than a versioned DMG in README text. This
  avoids leaving visitors on a stale installer after the next release.
- Attach a verified `.dmg` and matching `.sha256` file to every release.
  Disclose the actual signing and notarization status; do not present an
  ad-hoc build as Apple-verified or notarized, or an untested build as stable.
- Use the [issue chooser](https://github.com/ixiehao/MP4Flow/issues/new/choose)
  for reproducible bugs and feature requests. Keep security reports out of
  public issues.
- Keep the repository social preview and the website Open Graph image aligned;
  both should use the original project social card described below.

## Social preview

**Copy:** `MP4Flow · Video to MP4. Seriously simple.`

Use [`website/assets/social-preview.jpg`](../website/assets/social-preview.jpg) for
the repository social preview. It is a 1280 × 640 px JPEG (under GitHub's 1 MB
recommendation), uses the real English MP4Flow crop window with *Tears of
Steel*, and contains original project artwork around that screenshot.
The film credit and CC BY 3.0 URL are included on the card; see
[media credits](MEDIA-CREDITS.md).

Regenerate it on macOS after changing the real workspace capture or app icon:

```sh
swift Scripts/create-social-preview.swift \
  website/assets/mp4flow-app-icon.png \
  website/assets/mp4flow-v150-crop-en.jpg \
  website/assets/social-preview.jpg
```

The website publishes this same card through Open Graph and Twitter metadata.
Upload it in the repository's GitHub social-preview setting as well, so GitHub
links and the website share one recognisable visual identity.

The current release workflow uses ad-hoc signing without notarization and does not require a Developer ID certificate. Publish only after the relevant checks in [RELEASE-CHECKLIST.md](RELEASE-CHECKLIST.md), attach the verified `.dmg` and matching `.sha256` file, and summarize the matching `CHANGELOG.md` section in English, Simplified Chinese, Japanese and Korean. State the unnotarized status and any remaining test limitations accurately.
