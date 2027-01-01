import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile, mkdtemp, rm, stat } from 'node:fs/promises';
import path from 'node:path';
import os from 'node:os';
import { createHash } from 'node:crypto';
import { appVersion, buildSite, languages, localePath, readCatalogs, siteURL } from '../build-website.mjs';
import { shareImagePath } from "../../website/share-image.mjs";
import { guidePath, tutorialContent } from '../../website/tutorials.mjs';

// Screenshot file names carry the capture set that produced them, so one kind
// can be recaptured (for example after the Export Settings sheet grew) without
// renaming the other five. Read the set from the manifest instead of pinning it.
const captures = JSON.parse(await readFile(new URL('../../website/screenshots.json', import.meta.url))).screenshots;
const captureSet = kind => {
  const set = /^assets\/mp4flow-(v\d+)-/.exec(captures[kind].en.src)?.[1];
  assert.ok(set, `${kind}: file name must carry the capture set`);
  return set;
};

test('seven canonical pages are complete, crawlable and use matching real screenshots', async t => {
  const output = await mkdtemp(path.join(os.tmpdir(), 'mp4flow-website-test-'));
  t.after(() => rm(output, { recursive: true, force: true }));
  await buildSite(output);
  const catalogs = await readCatalogs();
  const sprite = await readFile(path.join(output, 'assets/tabler-icons.svg'), 'utf8');
  const shots = new Set();
  const titles = new Set();
  const descriptions = new Set();
  for (const language of languages) {
    await t.test(language.id, async () => {
      const pageDir = path.join(output, localePath(language.id));
      const html = await readFile(path.join(pageDir, 'index.html'), 'utf8');
      assert.ok(html.includes(`lang="${language.locale}"`));
      assert.ok(html.includes(`<link rel="canonical" href="${siteURL}${localePath(language.id)}"`));
      assert.doesNotMatch(html, /\{\{|undefined|语言菜单中 English/);
      assert.equal((html.match(/<h1\b/g) ?? []).length, 1);
      const copy = catalogs[language.id];
      assert.ok(html.includes(`<title>${copy.pageTitle}</title>`));
      assert.match(copy.pageTitle, /MP4Flow.*MP4.*Mac|MP4Flow.*Mac.*MP4/);
      titles.add(copy.pageTitle);
      descriptions.add(copy.pageDescription);
      assert.ok(html.includes(copy.heroFormats));
      assert.doesNotMatch(html, /<meta name="keywords"/i);
      const faq = html.match(/<section class="faq-section"[^>]*>([\s\S]*?)<\/section>/)?.[1];
      assert.ok(faq, 'FAQ must be available in static HTML');
      assert.equal((faq.match(/<details>/g) ?? []).length, 5);
      const segmentsGuide = tutorialContent.guides['remove-middle-from-video'][language.id];
      const segmentsRoute = guidePath('remove-middle-from-video', language.id);
      if (segmentsGuide) {
        assert.ok(faq.includes(segmentsRoute), 'the answer links to the localized walkthrough');
      } else {
        assert.ok(!faq.includes(segmentsRoute), 'link only to published walkthrough editions');
      }
      for (const topic of ['Formats', 'Segments', 'Privacy', 'Quality', 'Setup']) {
        assert.ok(faq.includes(copy[`faq${topic}Q`]), `${language.id}: FAQ question ${topic}`);
        assert.ok(faq.includes(copy[`faq${topic}A`]), `${language.id}: FAQ answer ${topic}`);
      }
      assert.ok(faq.includes('data-install-guide'));
      assert.equal((html.match(/data-language="/g) ?? []).length, 8);
      assert.equal((html.match(/aria-current="page"/g) ?? []).length, 1);
      assert.equal((html.match(/<link rel="alternate" hreflang=/g) ?? []).length, 8);
      assert.ok(html.includes(catalogs[language.id].installTitle));
      const setup = html.match(/<dialog class="install-dialog"[\s\S]*?<\/dialog>/)?.[0];
      const fallback = html.match(/<noscript>[\s\S]*?<\/noscript>/)?.[0];
      const resourceLocale = language.id === 'zh' ? 'zh-Hans' : language.id;
      const strings = await readFile(new URL(`../../AppResources/${resourceLocale}.lproj/Localizable.strings`, import.meta.url), 'utf8');
      const installerLabel = strings.match(/^"一键安装依赖" = "([^"]+)";$/m)?.[1];
      assert.ok(installerLabel);
      const readmeName = language.id === 'en' ? 'README.md' : `docs/readme/README.${language.id === 'zh' ? 'zh-CN' : language.id}.md`;
      const readme = await readFile(new URL(`../../${readmeName}`, import.meta.url), 'utf8');
      for (const guide of [setup, fallback, readme]) {
        assert.ok(guide?.includes(copy.installWithHomebrew));
        assert.ok(guide.includes(copy.installWithoutHomebrew));
        assert.ok(guide.includes('https://brew.sh/'));
        assert.ok(guide.includes(copy.installStepThree));
        assert.equal(guide.split(installerLabel).length - 1, 2, 'both branches use the actual App button label');
      }
      const schema = JSON.parse(html.match(/id="software-schema"[^>]*>([\s\S]*?)<\/script>/)[1]);
      assert.deepEqual(schema.inLanguage, languages.map(l => l.locale));
      assert.equal(schema.url, siteURL + localePath(language.id));
      assert.equal(schema.description, catalogs[language.id].pageDescription);
      assert.equal(schema.applicationCategory, 'MultimediaApplication');
      assert.equal(schema.softwareVersion, appVersion);
      for (const [arch, model] of [['arm64', 'AppleSilicon'], ['x86_64', 'Intel']]) {
        assert.ok(html.includes(`data-download-arch="${arch}" href="https://github.com/ixiehao/MP4Flow/releases/download/v${appVersion}/MP4Flow-${appVersion}-Mac-${model}.dmg"`));
      }
      assert.ok(html.includes(`href="https://github.com/ixiehao/MP4Flow/releases/download/v${appVersion}/SHA256SUMS.txt"`));
      assert.ok(html.includes(copy.lightweightLabel));
      assert.ok(html.includes(copy.nativeLabel));
      assert.ok(html.includes(copy.chipGuide));
      assert.match(copy.downloadNote, /FFmpeg.*ffprobe/);
      assert.equal(schema.mainEntityOfPage, schema.url);
      assert.equal(schema.softwareRequirements, 'FFmpeg; ffprobe');
      assert.equal(schema.image, `${siteURL}assets/mp4flow-app-icon.webp`);
      assert.equal(schema.screenshot.contentUrl, `${siteURL}assets/screens/mp4flow-v150-queue-${language.id}-1120.webp`);
      assert.equal(schema.screenshot.isBasedOn.license, 'https://creativecommons.org/licenses/by/3.0/');
      assert.equal(schema.screenshot.inLanguage, language.locale);
      assert.equal(schema.screenshot.caption, copy.stageAlt);
      assert.ok(!('aggregateRating' in schema) && !('review' in schema), 'do not invent ratings for rich results');
      assert.doesNotMatch(html, /"@type":"FAQPage"|"@type":"VideoObject"/);
      assert.deepEqual(schema.featureList, ['toolOneTitle', 'mergeTitle', 'exportTitle', 'recoveryTitle', 'toolTwoTitle', 'toolThreeTitle', 'toolFourTitle', 'aspectTitle', 'brightenTitle', 'denoiseTitle'].map(key => catalogs[language.id][key]));
      const features = html.match(/<section class="tools-section"[\s\S]*?<section class="workflow"/)[0];
      const headings = [...features.matchAll(/<h3[^>]*>([\s\S]*?)<\/h3>/g)].map(match => match[1].replace(/<[^>]+>/g, '').replace(/&amp;|&lt;|&gt;|&quot;|&#39;/g, entity => ({ '&amp;': '&', '&lt;': '<', '&gt;': '>', '&quot;': '"', '&#39;': "'" })[entity]));
      for (const key of ['toolOneTitle', 'mergeTitle', 'recoveryTitle', 'toolTwoTitle', 'cropRotateTitle', 'aspectTitle', 'adjustTitle', 'exportTitle']) {
        assert.equal(headings.filter(title => title === copy[key]).length, 1, `${language.id}: ${key} has one introduction`);
      }
      assert.equal((features.match(/<h3[ >]/g) ?? []).length, 8, 'each feature group is introduced once');
      assert.doesNotMatch(html, /data-tour-tab|data-tour-panel|class="tour-|href="[^"]+\.jpg"/);
      assert.ok(!('tourLabel' in copy) && !('tourOpen' in copy) && !('tourHint' in copy), 'remove obsolete screenshot UI copy');
      assert.ok(html.includes('id="merge-clips"'));
      assert.ok(html.includes('id="image-adjustments"'));
      assert.ok(html.includes('id="light-denoise"'));
      assert.ok(html.includes(catalogs[language.id].adjustNote));
      assert.equal(schema.offers.price, '0');
      const image = html.match(/id="hero-app-screen" src="([^"]+)"/)[1];
      assert.ok(image.endsWith(`mp4flow-v150-queue-${language.id}-720.webp`));
      const bytes = await readFile(path.resolve(pageDir, image));
      assert.equal(bytes.toString('ascii', 8, 12), 'WEBP');
      assert.match(html, /id="hero-app-screen"[^>]*fetchpriority="high"/);
      assert.doesNotMatch(html, /id="hero-app-screen"[^>]*loading="lazy"/);
      await checkShareImage(output, html, language.id);
      shots.add(bytes.toString('base64'));
      for (const state of ['crop', 'aspect', 'adjust', 'trim', 'export']) {
        assert.ok(features.includes(`id="demo-${state}"`), 'preserve existing shared feature links');
        assert.ok(features.includes(`mp4flow-${captureSet(state)}-${state}-${language.id}-`));
      }
      assert.ok(features.includes('class="feature-card feature-wide" id="trim-video"'), 'the dual trim capture spans the row');
      assert.ok(features.includes('class="feature-card feature-split" id="image-adjustments"'), 'brightness and denoise keeps a balanced last row');
      assert.equal((features.match(/loading="lazy"/g) ?? []).length, 5);
      assert.equal((html.match(/https:\/\/mango.blender.org\/">Tears of Steel/g) ?? []).length, 1);
      assert.ok(html.includes('https://creativecommons.org/licenses/by/3.0/'));
      // Every local navigation target, file and SVG fragment must resolve.
      for (const [, ref] of html.matchAll(/(?:href|src)="([^"]+)"/g)) {
        if (/^https?:/.test(ref)) continue;
        const [pathname, hash] = ref.split('#');
        if (!pathname) {
          assert.ok(html.includes(`id="${hash}"`), `missing anchor ${ref}`);
          continue;
        }
        const file = path.resolve(pageDir, pathname.split('?')[0]);
        assert.ok(file.startsWith(output + path.sep) || file === output);
        assert.ok(await stat(file), `missing resource ${ref}`);
        if (hash && pathname.includes('tabler-icons.svg')) assert.ok(sprite.includes(`id="${hash}"`));
      }
    });
  }
  assert.equal(shots.size, 7, 'each locale needs its own screenshot');
  assert.equal(titles.size, 7, 'localized search titles must be distinct');
  assert.equal(descriptions.size, 7, 'localized search descriptions must be distinct');
  await t.test('English is the static default and the old English URL remains valid', async () => {
    const english = await readFile(path.join(output, 'index.html'), 'utf8');
    const chinese = await readFile(path.join(output, 'zh/index.html'), 'utf8');
    const legacyEnglish = await readFile(path.join(output, 'en/index.html'), 'utf8');
    assert.ok(english.includes('<html data-language="en" data-root="./" lang="en">'));
    assert.ok(english.includes(`<title>${catalogs.en.pageTitle}</title>`));
    assert.ok(english.includes('hreflang="zh-CN" href="https://ixiehao.github.io/MP4Flow/zh/"'));
    assert.ok(chinese.includes('<html data-language="zh" data-root="../" lang="zh-CN">'));
    assert.ok(chinese.includes('rel="canonical" href="https://ixiehao.github.io/MP4Flow/zh/"'));
    assert.ok(legacyEnglish.includes('<html data-language="en" data-root="../" lang="en">'));
    assert.ok(legacyEnglish.includes('rel="canonical" href="https://ixiehao.github.io/MP4Flow/"'));
    assert.ok(legacyEnglish.includes('id="hero-app-screen" src="../assets/screens/mp4flow-v150-queue-en-720.webp"'));
    assert.ok(legacyEnglish.includes('href="../zh/" lang="zh-CN"'));
    const readme = await readFile(new URL('../../README.md', import.meta.url), 'utf8');
    const chineseReadme = await readFile(new URL('../../docs/readme/README.zh-CN.md', import.meta.url), 'utf8');
    assert.ok(readme.includes('[Website](https://ixiehao.github.io/MP4Flow/)'));
    assert.ok(chineseReadme.includes('[官方网站](https://ixiehao.github.io/MP4Flow/zh/)'));
  });
  const sitemap = await readFile(path.join(output, 'sitemap.xml'), 'utf8');
  const guideLanguages = Object.keys(tutorialContent.locales);
  const guideCount = Object.keys(tutorialContent.guides).length * guideLanguages.length;
  assert.equal((sitemap.match(/<loc>/g) ?? []).length, languages.length + guideCount);
  assert.equal((sitemap.match(/xhtml:link/g) ?? []).length, 56 + guideCount * (guideLanguages.length + 1));
  assert.doesNotMatch(sitemap, /https:\/\/ixiehao.github.io\/MP4Flow\/en\//);
  assert.match(sitemap, /<loc>https:\/\/ixiehao.github.io\/MP4Flow\/zh\/<\/loc>/);
  await assert.rejects(stat(path.join(output, 'locales')));
  await assert.rejects(stat(path.join(output, 'Scripts')));
  const sample = await readFile(path.join(output, 'assets/tutorials/Patterns.mkv'));
  assert.equal(sample.subarray(0, 4).toString('hex'), '1a45dfa3');
  for (const [slug, guide] of Object.entries(tutorialContent.guides)) {
    for (const id of guideLanguages) {
      const route = guidePath(slug, id);
      const html = await readFile(path.join(output, route, 'index.html'), 'utf8');
      assert.ok(sitemap.includes(`<loc>${siteURL}${route}</loc>`));
      assert.ok(html.includes(`rel="canonical" href="${siteURL}${route}"`));
      assert.ok(html.includes(`<h1 id="guide-title">${guide[id].title}</h1>`));
      assert.equal((html.match(/<link rel="alternate" hreflang=/g) ?? []).length, guideLanguages.length + 1);
      assert.equal((html.match(/<li><h2>/g) ?? []).length, 3);
      const breadcrumbs = JSON.parse(html.match(/id="guide-breadcrumbs"[^>]*>([\s\S]*?)<\/script>/)[1]);
      assert.deepEqual(breadcrumbs.itemListElement.map(item => item.item),
        [siteURL + localePath(id), siteURL + route]);
    }
  }
});

test('42 localized captures match their provenance and actual file dimensions', async () => {
  const { screenshots, film, appVersion, captureNotes } = JSON.parse(await readFile(new URL('../../website/screenshots.json', import.meta.url)));
  assert.equal(appVersion, '1.5.0');
  assert.equal(film.license, 'CC BY 3.0');
  assert.deepEqual(Object.keys(screenshots).sort(), ['adjust', 'aspect', 'crop', 'export', 'queue', 'trim']);
  // A kind recaptured after the v1.5.0 set records its own provenance instead
  // of relabelling the untouched captures, and must say how it was produced.
  assert.equal(captureNotes.export.appVersion, '1.6.1');
  assert.match(captureNotes.export.captureDate, /^\d{4}-\d{2}-\d{2}$/);
  assert.match(captureNotes.export.method, /render/i);
  for (const kind of ['adjust', 'aspect', 'crop', 'queue']) {
    assert.equal(captureSet(kind), 'v150', `${kind}: untouched captures keep their set`);
    assert.ok(!(kind in captureNotes), `${kind}: only recaptured kinds carry a note`);
  }
  assert.equal(captureSet('export'), 'v161');
  // Trim was recaptured for 1.6.2 when the editor split into Single Range and
  // Multiple Segments layouts: both real sheets sit side by side in one file.
  // It is the only WebP capture, because the gutter and rounded panes need an
  // alpha channel that the JPEG masters of the other kinds cannot carry.
  assert.equal(captureSet('trim'), 'v162');
  assert.equal(captureNotes.trim.appVersion, '1.6.2');
  assert.match(captureNotes.trim.captureDate, /^\d{4}-\d{2}-\d{2}$/);
  assert.match(captureNotes.trim.method, /captur/i);
  assert.match(captureNotes.trim.method, /side by side/i);
  assert.match(captureNotes.trim.method, /alpha/i);
  for (const { id } of languages) assert.ok(screenshots.trim[id].width > screenshots.trim[id].height * 2.5, `${id}: trim shows both layouts`);
  const inspect = (bytes, kind) => {
    if (kind === 'trim') {
      assert.equal(bytes.subarray(0, 4).toString(), 'RIFF');
      assert.equal(bytes.subarray(8, 12).toString(), 'WEBP');
      const fourcc = bytes.subarray(12, 16).toString();
      if (fourcc === 'VP8L') {
        const bits = bytes.readUInt32LE(21);
        return { width: (bits & 0x3fff) + 1, height: ((bits >> 14) & 0x3fff) + 1, alpha: Boolean(bits & (1 << 28)) };
      }
      assert.equal(fourcc, 'VP8X', 'trim captures are extended WebP with an alpha chunk');
      // VP8X payload: flags at 20 (bit 4 marks alpha), then the 24-bit
      // width-1 / height-1 at 24 / 27, followed by the ALPH chunk at 30.
      assert.equal(bytes.subarray(30, 34).toString(), 'ALPH');
      return { width: bytes.readUIntLE(24, 3) + 1, height: bytes.readUIntLE(27, 3) + 1, alpha: Boolean(bytes[20] & 0x10) };
    }
    for (let offset = 2; offset + 8 < bytes.length;) {
      assert.equal(bytes[offset++], 0xff);
      const marker = bytes[offset++];
      const length = bytes.readUInt16BE(offset);
      if ([0xc0, 0xc1, 0xc2].includes(marker)) return { width: bytes.readUInt16BE(offset + 5), height: bytes.readUInt16BE(offset + 3) };
      offset += length;
    }
    throw new Error('Missing JPEG frame header');
  };
  for (const [kind, localized] of Object.entries(screenshots)) {
    const hashes = new Set();
    const extension = kind === 'trim' ? 'webp' : 'jpg';
    for (const { id } of languages) {
      const shot = localized[id];
      assert.equal(shot.src, `assets/mp4flow-${captureSet(kind)}-${kind}-${id}.${extension}`);
      const bytes = await readFile(new URL('../../website/' + shot.src, import.meta.url));
      const hash = createHash('sha256').update(bytes).digest('hex');
      assert.equal(hash, shot.sha256);
      const image = inspect(bytes, kind);
      assert.deepEqual({ width: image.width, height: image.height }, { width: shot.width, height: shot.height });
      assert.equal(Boolean(image.alpha), kind === 'trim', kind + ': only the Trim pair carries transparency');
      assert.ok(bytes.length < 550 * 1024, 'keep each capture lightweight');
      hashes.add(hash);
    }
    assert.equal(hashes.size, 7, kind + ': do not substitute another language’s capture');
  }
});

test('builder refuses output paths outside its dedicated build directories', async () => {
  await assert.rejects(buildSite('/tmp/unrelated-content'), /Output must be/);
});

async function checkShareImage(output, html, id) {
  const image = shareImagePath(id);
  const jpeg = await readFile(path.join(output, image));
  assert.equal(jpeg.subarray(0, 3).toString('hex'), 'ffd8ff', 'share cards are JPEG so every unfurler reads them');
  let frame = null;
  for (let offset = 2; offset + 8 < jpeg.length;) {
    assert.equal(jpeg[offset++], 0xff);
    const marker = jpeg[offset++];
    const length = jpeg.readUInt16BE(offset);
    if ([0xc0, 0xc1, 0xc2].includes(marker)) { frame = { height: jpeg.readUInt16BE(offset + 3), width: jpeg.readUInt16BE(offset + 5) }; break; }
    offset += length;
  }
  assert.deepEqual(frame, { width: 1200, height: 630 });
  assert.ok(jpeg.length < 160 * 1024, 'keep the share card inside a single-fetch budget');
  for (const [attribute, name] of [['property', 'og:image'], ['name', 'twitter:image']]) {
    assert.ok(html.includes(`<meta ${attribute}="${name}" content="${siteURL}${image}"`));
  }
  assert.ok(html.includes('property="og:image:type" content="image/jpeg"'));
  assert.ok(html.includes('property="og:image:width" content="1200"'));
  assert.ok(html.includes('property="og:image:height" content="630"'));
}

test('shared responsive screenshots are compact lossy WebP assets with verified provenance', async () => {
  const optimized = JSON.parse(await readFile(new URL('../../website/web-images.json', import.meta.url)));
  const originals = JSON.parse(await readFile(new URL('../../website/screenshots.json', import.meta.url))).screenshots;
  assert.deepEqual(Object.keys(optimized).sort(), Object.keys(originals).sort());
  let total = 0;
  for (const [kind, localized] of Object.entries(optimized)) {
    assert.deepEqual(Object.keys(localized).sort(), languages.map(x => x.id).sort());
    for (const { id } of languages) {
      const shot = localized[id];
      const original = originals[kind][id];
      assert.equal(shot.sourceSHA256, original.sha256);
      assert.ok(shot.standard.width < shot.large.width && shot.large.width < original.width);
      for (const variant of [shot.standard, shot.large]) {
        const bytes = await readFile(new URL('../../website/' + variant.src, import.meta.url));
        total += bytes.length;
        assert.equal(bytes.length, variant.bytes);
        assert.equal(createHash('sha256').update(bytes).digest('hex'), variant.sha256);
        assert.equal(bytes.toString('ascii', 0, 4), 'RIFF');
        assert.equal(bytes.toString('ascii', 8, 12), 'WEBP');
        // Lossy WebP keeps a VP8X header so it can carry the VP8L/VP8 payload
        // plus the ALPH chunk that holds the rounded window mask and the Trim
        // gutter. A plain VP8L here would mean someone re-encoded losslessly.
        assert.equal(bytes.toString('ascii', 12, 16), 'VP8X');
        assert.equal(bytes.subarray(30, 34).toString(), 'ALPH', 'corners must use transparency');
        assert.equal(Boolean(bytes[20] & 0x10), true, 'alpha flag must be set');
        assert.equal(bytes.readUIntLE(24, 3) + 1, variant.width);
        assert.equal(bytes.readUIntLE(27, 3) + 1, variant.height);
        assert.equal(variant.height, Math.round(original.height * variant.width / original.width));
        assert.ok(bytes.length < 120 * 1024, 'keep each responsive variant lightweight');
      }
    }
  }
  // The whole seven-language, two-variant set must stay inside one mobile budget.
  assert.ok(total < 3.6 * 1024 * 1024, `screenshot payload grew to ${Math.round(total / 1024)} KB`);
});

test('web navigation uses lightweight, unchanged icons embedded in the App artwork', async () => {
  const appIcon = await readFile(new URL('../../AppResources/AppIcon.icns', import.meta.url));
  for (const size of [128, 256]) {
    const icon = await readFile(new URL(`../../website/assets/mp4flow-icon-${size}.png`, import.meta.url));
    assert.equal(icon.subarray(0, 8).toString('hex'), '89504e470d0a1a0a');
    assert.equal(icon.readUInt32BE(16), size);
    assert.equal(icon.readUInt32BE(20), size);
    assert.ok(appIcon.includes(icon), 'reuse original App artwork without regeneration');
    assert.ok(icon.length < (size === 128 ? 32 : 96) * 1024, 'keep small UI assets lightweight');
  }
  const template = await readFile(new URL('../../website/index.html', import.meta.url), 'utf8');
  assert.equal((template.match(/class="wordmark-icon" src="assets\/mp4flow-icon-128.png"/g) ?? []).length, 2);
});

test('new adjustment icon uses the exact App Tabler Outline paths', async () => {
  const sprite = await readFile(new URL('../../website/assets/tabler-icons.svg', import.meta.url), 'utf8');
  const source = await readFile(new URL('../../Sources/FastConvert/Resources/TablerOutline/sun.svg', import.meta.url), 'utf8');
  const symbol = sprite.match(/<symbol id="sun"[^>]*>([\s\S]*?)<\/symbol>/)?.[1];
  assert.ok(symbol);
  assert.deepEqual([...symbol.matchAll(/<path\s+d="([^"]+)"/g)].map(match => match[1]), [...source.matchAll(/<path\s+d="([^"]+)"/g)].map(match => match[1]));
});

test('seven READMEs cover all ten features and use current App action names', async () => {
  const catalogs = await readCatalogs();
  for (const language of languages) {
    const suffix = language.id === 'en' ? '' : `.${language.id === 'zh' ? 'zh-CN' : language.id}`;
    const readmeURL = new URL(language.id === 'en' ? '../../README.md' : `../../docs/readme/README${suffix}.md`, import.meta.url);
    const readme = await readFile(readmeURL, 'utf8');
    const resource = language.id === 'zh' ? 'zh-Hans' : language.id;
    const app = await readFile(new URL(`../../AppResources/${resource}.lproj/Localizable.strings`, import.meta.url), 'utf8');
    const label = key => app.match(new RegExp(`"${key}"\\s*=\\s*"([^"]+)";`))[1];
    for (const key of ['toolOneTitle', 'mergeTitle', 'exportTitle', 'recoveryTitle', 'toolTwoTitle', 'toolThreeTitle', 'toolFourTitle', 'aspectTitle', 'brightenTitle', 'denoiseTitle']) {
      assert.ok(readme.includes(`| **${catalogs[language.id][key]}** |`), `${language.id}: ${key}`);
    }
    for (const key of ['画面编辑', '画面调整', '应用编辑', '开始转换']) assert.ok(readme.includes(`**${label(key)}**`), `${language.id}: ${key}`);
    const dependencyMenu = `${label('menu.help')} → ${label('检查依赖…')}`;
    assert.ok(catalogs[language.id].installIntro.includes(dependencyMenu), `${language.id}: website dependency menu`);
    assert.ok(readme.includes(dependencyMenu), `${language.id}: README dependency menu`);
    assert.ok(!readme.includes(`**${label('裁切与比例')} →`), language.id);
    assert.match(readme, /HDR/);
    assert.ok((readme.match(/https:\/\/github\.com\/ixiehao\/MP4Flow\/releases\/latest/g) ?? []).length >= 2, language.id);
    assert.doesNotMatch(readme, /releases\/download\/v\d/);
    const paths = [...readme.matchAll(/<img src="([^"]*website\/assets\/screens\/[^"]+)" alt="[^"]+" width="(\d+)"/g)];
    assert.equal(paths.length, 6);
    for (const [, image, width] of paths) {
      assert.match(image, new RegExp(`-${language.id}-\\d+\\.webp$`));
      assert.ok(Number(width) <= 790);
      assert.ok(await stat(new URL(image, readmeURL)));
    }
    assert.match(readme, /https:\/\/mango\.blender\.org\//);
    assert.match(readme, /https:\/\/creativecommons\.org\/licenses\/by\/3\.0\//);
    assert.doesNotMatch(readme, /mp4flow-v130/);
  }
});

test('secondary text stays legible on the surfaces it sits on', async () => {
  const css = await readFile(new URL('../../website/styles.css', import.meta.url), 'utf8');
  const token = name => css.match(new RegExp(`--${name}:\\s*(#[0-9a-f]{6})`, 'i'))?.[1];
  const luminance = hex => {
    const [r, g, b] = [1, 3, 5].map(index => parseInt(hex.slice(index, index + 2), 16) / 255)
      .map(value => value <= 0.04045 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4);
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  };
  const contrast = (a, b) => {
    const [high, low] = [luminance(a), luminance(b)].sort((x, y) => y - x);
    return (high + 0.05) / (low + 0.05);
  };
  // The page paints secondary copy on white, on the pale card surface and on
  // the download tint, so each pair has to clear 4.5:1 on its own.
  const surfaces = ['#ffffff', '#f3f6fb', '#eff5ff', '#f8faff'];
  for (const name of ['muted', 'note']) {
    const color = token(name);
    assert.ok(color, `--${name} is defined`);
    for (const surface of surfaces) {
      assert.ok(contrast(color, surface) >= 4.5, `--${name} on ${surface}`);
    }
  }
  // Body and caption sizes come from the named scale; nothing readable drops
  // below 12 px.
  const sizes = [...css.matchAll(/font-size:\s*\.(\d+)rem/g)].map(match => Number(`0.${match[1]}`) * 16);
  assert.ok(sizes.every(size => size >= 12), `unexpected small size: ${Math.min(...sizes)}`);
});
