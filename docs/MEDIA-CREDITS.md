# Demonstration media and screenshots

## Tears of Steel

The current website, seven READMEs and social card show excerpts from
**Tears of Steel (2012)** inside the real MP4Flow application.

**(CC) Blender Foundation | [mango.blender.org](https://mango.blender.org/)**

- Licence: [Creative Commons Attribution 3.0 Unported (CC BY 3.0)](https://creativecommons.org/licenses/by/3.0/).
- Official permission and attribution: [Mango sharing page](https://mango.blender.org/sharing/).
- Film source: [official 720p movie](https://download.blender.org/demo/movies/ToS/tears_of_steel_720p.mov).
- English subtitle source: [official TOS-en.srt](https://download.blender.org/demo/movies/ToS/subtitles/TOS-en.srt), by the film project and its volunteer translators.

Film excerpts were trimmed and transcoded for demonstration. The crop and
image-adjustment examples were produced in MP4Flow. The aspect example uses
a deliberately stretched derivative, then restores its original **640:267**
display ratio through the application's custom-ratio controls. These are
interface demonstrations, not before/after quality benchmarks.

Only still application screenshots and the social card are published here.
The film, audio and subtitle files are not included in the repository or app.
The separately distributed original soundtrack has its own licence; it is
not redistributed with these assets.

The film remains under CC BY 3.0; MP4Flow's MIT licence does not replace its
licence. The film's creators, actors and sponsors do not endorse MP4Flow.
Their logos, trademarks and personality rights are not granted by the film
licence.

## Capture provenance

- App: **MP4Flow 1.5.0**, release source
  [`3ba503f`](https://github.com/ixiehao/MP4Flow/commit/3ba503f071fed188a19a17121c44618c9a5054a4).
- Captured on 1 November 2026 in a separate test application identity, with
  the same application code as the published release. Production media,
  preferences and queue were not used or changed.
- Six states in **all seven interface languages**: conversion queue, export
  settings, trim, crop, aspect correction and image adjustments.
- `website/assets/mp4flow-v150-{state}-{language}.jpg` are actual native-window
  captures. UI text, selected options, film frames and progress were not
  painted over or generated. The empty top 60 pixels of the main-window
  capture were removed to omit macOS window chrome and its sharing indicator;
  all other windows retain their complete content. Images were resized and
  JPEG-compressed for the web.
- The export state was recaptured for 1.6.1 as
  `website/assets/mp4flow-v161-export-{language}.jpg` (1280 × 1240) because the
  sheet grew to 620 pt. It is an offscreen render of the shipped Export
  Settings view inside a real `NSWindow`, taken from the same source tree — not
  a screen capture. Its switches keep the knob position but not the accent
  fill, and the guide image shows the synthetic demo sample rather than the
  film. [`website/screenshots.json`](../website/screenshots.json) records both
  facts under `captureNotes.export`.
- [`website/screenshots.json`](../website/screenshots.json) records exact image
  dimensions and SHA-256 hashes. Originals and local capture records remain
  outside the published site.
- The website and READMEs share transparent, lossless WebP derivatives in
  `website/assets/screens/`. The card encodes a resampled capture and masks only
  its outer corners. Widths, byte counts and hashes are recorded in
  [`website/web-images.json`](../website/web-images.json).

Prepare a fresh set of captured windows on macOS with:

```sh
swift Scripts/prepare-website-screenshots.swift \
  /path/to/raw-captures website/assets website/screenshots.json
swift Scripts/create-social-preview.swift \
  website/assets/mp4flow-app-icon.png \
  website/assets/mp4flow-v150-crop-en.jpg website/assets/social-preview.jpg
```

Generate the README derivatives with `cwebp` from `brew install webp`:

```sh
swift Scripts/prepare-web-screenshots.swift website
swift Scripts/create-website-social-cards.swift website
```

WebP is encoded losslessly so labels and controls do not acquire another layer
of compression artifacts. The JPEG sources remain available for the website
and existing links. Transparent PNG intermediates are temporary, not published.

The social card uses the **actual English crop window**, an original MP4Flow
layout and system fonts. It retains the full window proportions and includes
the film attribution and licence URL in the image. The website and READMEs
also provide clickable film and licence credits.

Older manually edited captures are retained for existing links; current
README, hero, feature and share metadata all reference the new assets.

## Multi-segment editing guide

The English, Simplified Chinese and Japanese guides use the existing synthetic
`Patterns.mov` sample. The images show MP4Flow 1.6.0 (build 31) after adding cuts
at 3 and 8 seconds and removing the middle segment. Each edition exported a
7-second, 640 × 360 MP4 from the same 12-second input.

The editor sheets were captured on 18 December 2026 with a separate test app
identity. Only the cropped sheets are published as lossless WebP. The
[tutorial catalog](../website/tutorials.json) records the screenshots’ dimensions,
version and SHA-256 hashes.
