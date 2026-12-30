# MP4Flow website maintenance

[Documentation index](README.md) · [Development](DEVELOPMENT.md)

## Source and public URLs

The existing GitHub Pages site stays at <https://ixiehao.github.io/MP4Flow/>.

| Language | Path |
| --- | --- |
| English | `/MP4Flow/` |
| 简体中文 | `/MP4Flow/zh/` |
| Français | `/MP4Flow/fr/` |
| Русский | `/MP4Flow/ru/` |
| Español | `/MP4Flow/es/` |
| 日本語 | `/MP4Flow/ja/` |
| 한국어 | `/MP4Flow/ko/` |

- `website/index.html` is the shared template; `website/locales/*.json` contains all public copy, accessible labels and metadata.
- `Scripts/build-website.mjs` uses Node.js standard libraries to generate `_site/`. No framework, package install or runtime translation request is required.
- Each generated page contains its full translation, canonical URL, reciprocal `hreflang` links, share metadata and structured data. The build also creates the sitemap for the seven home pages and the localized guides.
- English is served directly at the root, including without JavaScript. The old `/MP4Flow/en/` remains an English alias with the root as its canonical URL; only the seven canonical routes appear in the sitemap.
- Existing `?lang=en`, `?lang=ja` and other supported language links redirect to the corresponding page, preserving the section and other query parameters. Explicit page URLs take priority over browser language or old preferences.
- Query-language routing uses the generated language links rather than maintaining a second route map in JavaScript.
- Language links work without JavaScript. The installation guide has a no-script fallback.

Keep copy short and product-focused. Do not put implementation notes, language ordering or test results into marketing text. Maintain the same spacing rules across languages; allow natural text wrapping instead of hiding overflow or shrinking individual translations.

## Type, colour and spacing tokens

`website/styles.css` keeps one small token block at the top. Body copy and below names a step in `--text-2xs` … `--text-xl` (12, 13, 14, 15, 16, 17, 19 px); display sizes stay as `clamp()` values because the hero and section headings scale with the viewport. Section spacing lands on multiples of four so the rhythm does not drift as blocks are added.

Secondary text uses `--muted` and `--note`, each measured against every surface it can sit on (white, `#f3f6fb` cards, `#eff5ff` download panel, `#f8faff` export panel) and held at 5:1 or better, because the small print is 12 px. `Scripts/tests/website.test.mjs` fails the build if either colour drops below 4.5:1 on any of those surfaces, or if a named size falls under 12 px — adjust the token, not the individual rule.

Chinese, Japanese and Korean headings opt out of the Latin negative tracking: `h1` is held at -0.01em and the smaller tiers at 0, with 1.85 line-height for body copy. Latin display tracking stays as designed.

## Feature content and layout

The feature section has one reading order, without a second screenshot menu or a repeated feature grid. Three concise summaries cover Smart Convert, Merge Clips and Queue Recovery. Four visual articles cover Trim, Crop & Rotate, Aspect Correction and Brightness & Denoise. One wider article explains Export Settings. Together these eight groups cover the same ten capabilities listed in the READMEs and structured data.

Every visual article matches its localized App image with one description. Images are static illustrations: no full-size link, zoom cursor, switching controls or explanatory “real screenshot” labels. Keep existing `#demo-*`, merge, aspect, adjustment and export anchors valid for previously shared links. All feature content is already present in the HTML and remains visible without JavaScript.

Trim is the one exception to the two-column grid. Since v1.6.2 its capture is a wide side-by-side of the Single Range and Multiple Segments layouts, so the Trim card spans the full row with its copy above the image (`.feature-wide`) and `sizes` describes the wider slot. That file already carries two rounded panes and a transparent gutter, so it takes no CSS `border-radius` or box shadow; a `drop-shadow()` filter follows the two panes instead. Brightness & Denoise closes the grid with `.feature-split`, copy beside the capture on the same full row, so the odd card never sits alone in a half-empty row. At phone widths both fall back to copy above image like the other cards.

Brightness and denoise share the App's Edit Video panel. Mention live preview, optional light denoise, SDR re-encoding and possible softening once in that article. Crop and rotation share one explanation; preserve aspect ratio when describing rotation. Aspect Correction must state live preview and custom proportions. Merging works with unedited waiting clips: compatible inputs can be copied directly; Compatible Merge re-encodes mismatched formats. Export size is an estimate and can reduce quality; all audio tracks are kept by default. Do not claim universal lossless conversion.

Phone layouts show one visual article per row; wider screens use two columns, with Trim and Brightness & Denoise spanning both. Keep image dimensions automatic with maximum bounds and a rounded mask on the actual image box, rather than clipping an object-fit letterbox. Use one film credit for the page in the footer. Do not repeat feature descriptions as tags, screenshot captions and another list.

The FAQ uses the same full-width, pale rounded panel as the surrounding sections. Place its heading beside the disclosure cards on desktop and above them on phones. Keep the native `details` controls, visible keyboard focus and a generous question hit area; long translations and expanded answers must remain inside their cards.

## Task guides

`website/tutorials.json` holds task guides in English, Simplified Chinese and Japanese, including a walkthrough for removing the middle of a video. The builder publishes standalone Guides pages with reciprocal language links, an equivalent Markdown page, and sitemap entries. Homepage links appear in those three languages.

Each guide uses a synthetic downloadable example, three steps and a check of the exported result. Each screenshot comes from the stated released App in an isolated macOS test session, or is rasterised from the shipped view when the panel changed after a release. Their version, dimensions, hashes, captions and alternate text are in the same catalog. A guide may override the catalog-wide `captureVersion` when only its own image was recaptured; the builder accepts both and validates the version format. Publish only the inspected WebP derivatives and the sample inputs.

## Native installer messaging

The hero highlights a lightweight native macOS app. “Under 4 MB” describes each compressed, architecture-specific DMG; it excludes separately installed FFmpeg/ffprobe. Keep that distinction visible in the download section. Apple Silicon (`arm64`) and Intel (`x86_64`) downloads are explicit choices, with an About This Mac hint; do not infer CPU architecture from a browser user agent. The static generator reads the release version from `AppResources/Info.plist` for the tagged download URLs and `SoftwareApplication.softwareVersion`. Publish `MP4Flow-<version>-Mac-AppleSilicon.dmg` and `MP4Flow-<version>-Mac-Intel.dmg` before the new URLs go live. Screenshot provenance retains its actual capture version.

## Images, icons and fonts

- Localized product screenshots use the two transparent WebP variants in `website/assets/screens/`. The homepage uses responsive candidates, a high-priority hero and lazy feature figures. The seven READMEs use the same larger files through relative paths and explicit display widths. Derivatives are lossy WebP at quality 90 with `-alpha_q 100`, which measured 40–47 dB PSNR against the lossless render while cutting the whole seven-language set from 13.5 MB to 3.2 MB; the alpha plane stays bit-exact so the rounded corners and the Trim gutter do not shift. A homepage view now transfers about 280 KB of images instead of 862 KB.
- `website/screenshots.json` records the real v1.5.0 JPEG captures and later recaptured sets, and `website/web-images.json` records their derivatives. Run `swift Scripts/prepare-web-screenshots.swift website` with `cwebp` available to rebuild them. The JPEG captures stay in the repository for provenance and are not published; superseded sets are removed once the manifest points at a newer capture. See [media credits](MEDIA-CREDITS.md) for the film attribution.
- Publish only what a page can request. `Scripts/build-website.mjs` copies `assets/screens/`, `assets/tutorials/`, the icons, the sprite and the share cards, and skips every master listed in `screenshots.json` plus the 1024 px icon artwork and the repository preview. The masters stay in the repository as provenance and as inputs for the social-card scripts; publishing them added roughly 13 MB of files no page links to. The published `_site` is 9.7 MB, most of it the downloadable tutorial samples.
- `SoftwareApplication.image` points at `website/assets/mp4flow-app-icon.webp` (1024 px, 85 KB) instead of the 881 KB PNG master. The PNG stays in the repository as the source artwork for the 128/256 px icons and the GitHub preview.
- The export-settings capture was replaced by a v1.6.1 set after the sheet grew to 620 pt: `assets/mp4flow-v161-export-{language}.jpg` and the matching `assets/screens/` derivatives, plus `captureNotes.export` in the manifest. File names carry the capture set, so one kind can be recaptured without renaming the other five; the builder and tests read the set from the manifest. Capture it with `Tests/FastConvertTests/ExportPanelSnapshotTests` (`MP4FLOW_SITE_CAPTURE_DIR`, `MP4FLOW_SITE_SAMPLE_MKV`, `MP4FLOW_SITE_SAMPLE_MOV`) and encode as described in the media credits. Switch fills have no accent colour in that offscreen path; do not mistake the grey track for an off switch.
- The trim capture was replaced by a v1.6.2 set once the editor offered separate Single Range and Multiple Segments layouts: `assets/mp4flow-v162-trim-{language}.webp` (3136 × 1106) place the two real 760 × 553 pt sheets side by side with a 96 px transparent gap. Each sheet is cut to a 50 px rounded rectangle inside the window's own corner, so the desktop wallpaper and window shadow behind it are gone; UI text, film frames and values are not redrawn or localised inside the image. This is the only WebP master because the gutter and corners need an alpha channel. The derivatives are 840 and 1680 px wide, keep that transparency, and are not clipped again; `captureNotes.trim` records the isolated capture method, and the Trim card grows to a full-width row to keep both panes legible.
- The guides keep the original localized full-size image link and load step images lazily. The wide conversion image also has a 660px lossless WebP variant. Its dimensions and both hashes are recorded in `website/tutorials.json`.
- Website and guide share metadata use the matching locale's 1200 × 630 sRGB JPEG card (quality 0.88, about 120 KB instead of the 380 KB PNG it replaced). JPEG keeps the card readable by every unfurl service — Facebook and LinkedIn still ignore WebP for `og:image`. Run `swift Scripts/create-website-social-cards.swift website` to re-render from localized capture and website copy. The existing 1280 × 640 GitHub repository preview remains a separate asset.
- UI icons use the local `website/assets/tabler-icons.svg` sprite. Shared paths are copied unchanged from the App's curated Tabler Icons Outline v3.49.0 set in `Sources/FastConvert/Resources/TablerOutline/`. Website-only icons (`arrows-join`, `wave-sine`, `brand-github`) come unchanged from the same upstream release.
- The product logo and favicon use the real App artwork. Font rendering uses the operating system's fonts; no webfont files are bundled or downloaded.
- Header/footer logos and favicon use the 128px PNG embedded in `AppResources/AppIcon.icns`; the touch icon uses its 256px PNG. Extract existing assets with `iconutil`, without regenerating or overwriting the original 1024px artwork. Tests compare these small PNGs with the bytes embedded in the App icon and guard their file sizes.
- Attribution and MIT terms: [`AppResources/ASSET_NOTICES.md`](../AppResources/ASSET_NOTICES.md).

## Search content and metadata

The October 2026 copy review used official product pages for [HandBrake](https://handbrake.fr/), [Shutter Encoder](https://www.shutterencoder.com/) and [Permute](https://software.charliemonroe.net/permute/). Apply the useful pattern—state the task, platform, common formats and starting steps clearly—without copying their copy or claiming their capabilities.

- Each language has its own descriptive MP4/Mac title and natural summary. Keep the established headline; use the visible category and format line to explain the product. Avoid keyword lists, hidden SEO text and arbitrary character limits presented as search-engine rules. See Google's [title](https://developers.google.com/search/docs/appearance/title-link) and [snippet](https://developers.google.com/search/docs/appearance/snippet) guidance.
- Native HTML disclosures answer questions about formats, removing part of a video, local processing, output size and installation. The editing answer links to the walkthrough in languages where it is available. Answers are in the initial HTML, usable without runtime translation, and reachable through the footer. Format support depends on codecs and the installed FFmpeg build. Never promise universally lossless conversion or smaller output.
- Keep canonical, reciprocal `hreflang`, localized sharing metadata and the seven-route sitemap consistent. Do not replace stable locale URLs with browser-language-only pages. Do not invent sitemap modification dates just to imply freshness. See [localized-page guidance](https://developers.google.com/search/docs/specialty/international/localized-versions).
- `SoftwareApplication` describes the multimedia app, actual dependencies/architectures, original icon and matching localized screenshot. Basic schema validity does not establish eligibility for Google's software rich result: its [requirements](https://developers.google.com/search/docs/appearance/structured-data/software-app) include a real rating or review. Do not fabricate those fields. The screenshot is an image, not a `VideoObject`; Google [retired FAQ rich results in May 2026](https://developers.google.com/search/updates), so the useful FAQ needs no rich-result promise or extra `FAQPage` markup.
- Robots rules belong at **`https://ixiehao.github.io/robots.txt`**, managed by the host-root project. The copy at `/MP4Flow/robots.txt` does not control crawling. A root 404 is not a crawl prohibition; check the real root response and do not mistake project-file existence for an effective rule. Preserve other projects' policies when root rules are maintained. See Google's [location rules](https://developers.google.com/crawling/docs/robots-txt/create-robots-txt) and [HTTP handling](https://developers.google.com/crawling/docs/robots-txt/robots-txt-spec).

After publication, read back all locale HTML, shared assets and sitemap; verify the latest-release redirect. Search-engine discovery/indexing and ranking require subsequent crawling and measurement. Do not report Search Console submission, rich-result eligibility, ranking improvements or Core Web Vitals scores without actually verifying them.

## Preview and checks

Run from the repository root with Node.js 20+:

```sh
node --check website/app.js
node --test Scripts/tests/website.test.mjs
node Scripts/build-website.mjs
python3 -m http.server 8000 --bind 127.0.0.1 --directory _site
```

Open <http://127.0.0.1:8000/>. Rebuild and reload after editing the template, translations or assets. Do not serve the template directory directly.

The automated checks validate translation parity, seven static routes, metadata, FAQ answers, schema facts, sitemap alternates, local resources and distinct localized images. They also require one heading per feature group, absence of the removed screenshot controls, and valid legacy image-section anchors. The builder derives stylesheet and script cache versions from their file contents.

Check all seven languages in a browser at phone, tablet and desktop sizes, including both sides of the 520/640/760/960 px breakpoints. Check full images, natural aspect ratios, rounded corners, heading uniqueness, primary action hit areas, installation dialogs, optional libass guidance, FAQ expansion, language menu Enter/Escape/focus behavior and shared `#demo-*` links. Verify the effective CSS viewport when browser zoom is active; do not assume the requested device-pixel width equals `innerWidth`. Record any screenshot-tool scaling limitation separately from actual page layout. Store QA screenshots and reports under ignored `dist/`.

## Automated responsive checks

Website changes and pull requests run Playwright before Pages deployment. CI reads the actual language list from `website-test.config.mjs`, distributes all language tests across four Chromium shards and six WebKit shards with three workers per shard, and publishes only when every matrix job passes. CI uses the official Ubuntu 24.04 Playwright image matching the locked browser version and downloads the validated site artifact from the same workflow run. Pull requests never deploy; a failure keeps the existing public site.

From the repository root:

```sh
npm ci --ignore-scripts
npx playwright install chromium webkit
npm run check:website
npm run test:website
# Reproduce one CI shard:
npm run test:website -- --project=webkit --shard=1/6 --workers=3
# Focus on one language locally:
SITE_TEST_LANGUAGE=en npm run test:website -- --project=webkit
npm run test:website:report
```

The checks cover phone portrait/landscape, tablet and desktop sizes, both sides of this site's CSS breakpoints, actual mobile viewport width, local image decoding and aspect ratios, content overflow, overlapping controls, component bounds and column counts. They also check static HTML without JavaScript, language navigation and installation-dialog bounds, scrolling, Escape and focus restoration. Test fixtures deliberately inject overflow to verify that the guard rejects broken layouts. Intentional horizontal navigation/code scrolling and text ellipses are treated separately from unintended clipping.

MP4Flow builds and tests the generated `_site/` output, including all expanded FAQ answers. The test server uses the public URL prefix and starts/stops with Playwright. Set `SITE_TEST_PORT` if port 4173 is occupied. External requests are blocked for deterministic layout checks; upstream download availability still needs separate verification. Mobile browser emulation does not replace real-device review.

Download `website-report-*` from the workflow run's **Artifacts**; each browser/shard report is retained for 7 days. The HTML report includes failure screenshots, traces and geometry attachments; `test-results/report.json` provides counts. Run `npx playwright show-report <downloaded-playwright-report-directory>` to inspect a downloaded report. Test dependencies and reports are excluded from the published site. Local shared maintenance documents stay outside this repository.

## SEO and AI reading files

The existing static generator remains the source of translated product facts. `search-content.config.json` points to the actual language source and published directory. Python 3 standard-library tools generate an `index.md` beside each canonical HTML page and an `llms.txt` reading index from the rendered page, including installation notes and media credits. No runtime dependency, analytics, account or tracking is added.

```sh
npm run build:website
npm run check:website
npm run test:website
# Only after successful deployment and the public ownership file is reachable:
npm run notify:search
```

`Scripts/search-content.py --check` checks canonical/hreflang and sharing metadata, real static body text, schema, sitemap language coverage, Markdown parity and AI reading links. `--self-test` verifies text/link extraction and rejection of empty or stale content. Pages still requires all responsive browser checks before deployment. Generated reading files in `_site/` remain build artifacts; the project-scoped ownership key is maintained under `website/`.

A separate, project-scoped IndexNow ownership file is published at `indexnow-key.txt`. The deployment-dependent notification job first reads that public file, then submits only this site's canonical pages. HTTP 200 means received; 202 means received with ownership verification pending. A failed external notification warns and can be retried; core checks and deployment gates remain strict. Acceptance is not indexing or an AI citation.

Read back every language's raw HTML and Markdown, llms.txt, sitemap, assets and ownership file after deployment. Effective robots rules are managed at `https://ixiehao.github.io/robots.txt`; child project files do not replace the domain-root policy. Keep useful no-JavaScript content and language links. `llms.txt` is an optional reading aid, not an indexing guarantee. No Search Console or Bing Webmaster account submission is implied.

## Deployment

[The Pages workflow](../.github/workflows/deploy-pages.yml) validates and builds the site, then uploads **`_site/`**, never the template directory. It runs on relevant `main` changes and supports manual dispatch. The required CI `build` job also validates the website before merge.

Use the repository's protected-branch PR flow. After deployment, verify the public seven-language pages, screenshots, stylesheet, sitemap and legacy links. A passing local preview does not confirm that GitHub Pages has updated.
