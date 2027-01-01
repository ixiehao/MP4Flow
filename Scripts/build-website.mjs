import { readFile, writeFile, mkdir, cp, rm } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
import os from 'node:os';
import { createHash } from 'node:crypto';
import { guidePath, renderGuide, renderGuideCards, renderGuideLink, tutorialContent } from '../website/tutorials.mjs';
import { shareImageMeta, shareImagePath } from '../website/share-image.mjs';

export const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const appInfo = await readFile(path.join(root, 'AppResources/Info.plist'), 'utf8');
export const appVersion = appInfo.match(/<key>CFBundleShortVersionString<\/key>\s*<string>([^<]+)<\/string>/)?.[1];
if (!/^\d+\.\d+\.\d+$/.test(appVersion ?? '')) throw new Error('Invalid App version');
export const siteURL = 'https://ixiehao.github.io/MP4Flow/';
export const languages = [
  { id: 'en', locale: 'en', name: 'English', og: 'en_US' },
  { id: 'zh', locale: 'zh-CN', name: '简体中文', og: 'zh_CN' },
  { id: 'fr', locale: 'fr', name: 'Français', og: 'fr_FR' },
  { id: 'ru', locale: 'ru', name: 'Русский', og: 'ru_RU' },
  { id: 'es', locale: 'es', name: 'Español', og: 'es_ES' },
  { id: 'ja', locale: 'ja', name: '日本語', og: 'ja_JP' },
  { id: 'ko', locale: 'ko', name: '한국어', og: 'ko_KR' }
];
export const localePath = id => id === 'en' ? '' : `${id}/`;
const escape = value => String(value).replace(/[&<>"']/g, char => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[char]);

export async function readCatalogs() {
  const catalogs = {};
  for (const language of languages) {
    const catalog = JSON.parse(await readFile(path.join(root, `website/locales/${language.id}.json`), 'utf8'));
    if (Object.values(catalog).some(value => typeof value !== 'string' || !value.trim() || /[<>]/.test(value))) {
      throw new Error(`${language.id}: translations must be nonempty plain text`);
    }
    catalogs[language.id] = catalog;
  }
  const keys = Object.keys(catalogs.en).sort().join('|');
  for (const [id, catalog] of Object.entries(catalogs)) {
    if (Object.keys(catalog).sort().join('|') !== keys) throw new Error(`${id}: translation keys differ`);
  }
  return catalogs;
}

export function renderPage(template, language, copy, screenshots, assetVersions, pagePath = localePath(language.id)) {
  const url = siteURL + localePath(language.id);
  const prefix = pagePath ? '../' : './';
  const queue = screenshots.queue[language.id].large;
  const alternates = languages.map(l => `<link rel="alternate" hreflang="${l.locale}" href="${siteURL}${localePath(l.id)}" />`).join('\n    ');
  const schema = {
    '@context': 'https://schema.org', '@type': 'SoftwareApplication', '@id': `${siteURL}#software`,
    name: 'MP4Flow', softwareVersion: appVersion, applicationCategory: 'MultimediaApplication', operatingSystem: 'macOS 13 or later',
    description: copy.pageDescription, url, downloadUrl: 'https://github.com/ixiehao/MP4Flow/releases/latest',
    codeRepository: 'https://github.com/ixiehao/MP4Flow', license: 'https://github.com/ixiehao/MP4Flow/blob/main/LICENSE',
    isAccessibleForFree: true, inLanguage: languages.map(l => l.locale),
    author: { '@type': 'Person', name: 'ixiehao', url: 'https://github.com/ixiehao' },
    image: `${siteURL}assets/mp4flow-app-icon.webp`,
    screenshot: { '@type': 'ImageObject', contentUrl: siteURL + queue.src,
      caption: copy.stageAlt, inLanguage: language.locale, width: queue.width, height: queue.height,
      creditText: 'MP4Flow screenshot; Tears of Steel — (CC) Blender Foundation | mango.blender.org',
      isBasedOn: { '@type': 'CreativeWork', name: 'Tears of Steel (2012)', url: 'https://mango.blender.org/', license: 'https://creativecommons.org/licenses/by/3.0/' } },
    processorRequirements: 'Apple silicon or Intel', softwareRequirements: 'FFmpeg; ffprobe',
    mainEntityOfPage: url,
    featureList: ['toolOneTitle', 'mergeTitle', 'exportTitle', 'recoveryTitle', 'toolTwoTitle', 'toolThreeTitle', 'toolFourTitle', 'aspectTitle', 'brightenTitle', 'denoiseTitle'].map(key => copy[key]),
    offers: { '@type': 'Offer', price: '0', priceCurrency: 'USD' }
  };
  const meta = (kind, name, value) => `<meta ${kind}="${name}" content="${escape(value)}" />`;
  const head = [
    '<meta charset="UTF-8" />', '<meta name="viewport" content="width=device-width, initial-scale=1" />',
    '<meta name="theme-color" content="#f9fbff" />', '<meta name="author" content="ixiehao" />',
    '<meta name="robots" content="index,follow,max-image-preview:large" />',
    `<title>${escape(copy.pageTitle)}</title>`, meta('name', 'description', copy.pageDescription),
    `<link rel="canonical" href="${url}" />`, alternates,
    `<link rel="alternate" hreflang="x-default" href="${siteURL}" />`,
    `<link rel="alternate" type="text/markdown" href="${url}index.md" />`,
    `<link rel="describedby" type="text/plain" href="${siteURL}llms.txt" />`,
    meta('property', 'og:type', 'website'), meta('property', 'og:site_name', 'MP4Flow'),
    meta('property', 'og:url', url), meta('property', 'og:locale', language.og),
    ...languages.filter(l => l.id !== language.id).map(l => meta('property', 'og:locale:alternate', l.og)),
    meta('property', 'og:title', copy.pageTitle), meta('property', 'og:description', copy.pageDescription),
    shareImageMeta(siteURL, language.id, copy.stageAlt),
    meta('name', 'twitter:title', copy.pageTitle), meta('name', 'twitter:description', copy.pageDescription),
    '<link rel="icon" type="image/png" sizes="128x128" href="assets/mp4flow-icon-128.png" />',
    '<link rel="apple-touch-icon" sizes="256x256" href="assets/mp4flow-icon-256.png" />',
    `<link rel="stylesheet" href="styles.css?v=${assetVersions.styles}" />`,
    `<script id="software-schema" type="application/ld+json">${JSON.stringify(schema).replace(/</g, '\\u003c')}</script>`
  ].join('\n    ');
  const languageLinks = languages.map(l => `<a href="${prefix}${localePath(l.id)}" lang="${l.locale}" hreflang="${l.locale}" data-language="${l.id}"${l.id === language.id ? ' aria-current="page"' : ''}>${l.name}</a>`).join('\n          ');
  const guideLabel = tutorialContent.locales[language.id]?.nav;
  const guideNav = guideLabel ? `<a href="#guides">${escape(guideLabel)}</a>` : '';
  const releaseDownload = `https://github.com/ixiehao/MP4Flow/releases/download/v${appVersion}`;
  const values = { ...copy, head, languageLinks, guideNav, guideCards: renderGuideCards(language.id, prefix),
    segmentsGuideLink: renderGuideLink('remove-middle-from-video', language.id, prefix),
    armDownloadURL: `${releaseDownload}/MP4Flow-${appVersion}-Mac-AppleSilicon.dmg`,
    intelDownloadURL: `${releaseDownload}/MP4Flow-${appVersion}-Mac-Intel.dmg`, releaseChecksumURL: `${releaseDownload}/SHA256SUMS.txt`, scriptVersion: assetVersions.script, locale: language.locale, language: language.id, languageName: language.name,
    privacyURL: `https://github.com/ixiehao/MP4Flow/blob/main/docs/legal/PRIVACY${language.id === 'ja' ? '.ja' : ''}.md` };
  for (const [kind, localized] of Object.entries(screenshots)) {
    const { standard, large } = localized[language.id];
    values[kind + 'Source'] = standard.src;
    values[kind + 'SourceSet'] = [standard, large].map(variant => `${prefix}${variant.src} ${variant.width}w`).join(', ');
    values[kind + 'Width'] = standard.width;
    values[kind + 'Height'] = standard.height;
    values[kind + 'Ratio'] = (large.width / large.height).toFixed(6);
  }
  let result = template.replace(/\{\{(\w+)\}\}/g, (_, key) => {
    if (!(key in values)) throw new Error(`Missing template value: ${key}`);
    return ['head', 'languageLinks', 'guideNav', 'guideCards', 'segmentsGuideLink'].includes(key) ? values[key] : escape(values[key]).replace(/\n/g, '<br />');
  });
  result = result.replace('<html lang=', `<html data-language="${language.id}" data-root="${prefix}" lang=`);
  result = result.replace(/(href|src)="(assets\/|styles\.css|app\.js)/g, `$1="${prefix}$2`);
  return result;
}

export async function buildSite(output = path.join(root, '_site')) {
  output = path.resolve(output);
  const isTestOutput = output.startsWith(path.join(os.tmpdir(), 'mp4flow-website-test-'));
  if (output !== path.join(root, '_site') && !isTestOutput) throw new Error('Output must be _site or an isolated test directory');
  const catalogs = await readCatalogs();
  const template = await readFile(path.join(root, 'website/index.html'), 'utf8');
  const version = async file => createHash('sha256').update(await readFile(path.join(root, 'website', file))).digest('hex').slice(0, 12);
  const [styles, script] = await Promise.all([version('styles.css'), version('app.js')]);
  const assetVersions = { styles, script };
  const { screenshots: captures } = JSON.parse(await readFile(path.join(root, 'website/screenshots.json'), 'utf8'));
  const screenshots = JSON.parse(await readFile(path.join(root, 'website/web-images.json'), 'utf8'));
  for (const [kind, localized] of Object.entries(captures)) {
    for (const { id } of languages) {
      const capture = localized[id];
      const { standard, large, sourceSHA256 } = screenshots[kind][id];
      if (sourceSHA256 !== capture.sha256 || standard.width >= large.width) throw new Error(`Invalid screenshot: ${kind}/${id}`);
      // The capture set in the file name is the version that produced it, so a
      // single kind can be recaptured without renaming the other five.
      const captureSet = /^assets\/mp4flow-(v\d+)-/.exec(capture.src)?.[1];
      if (!captureSet) throw new Error(`Invalid screenshot name: ${capture.src}`);
      for (const shot of [standard, large]) {
        if (shot.src !== `assets/screens/mp4flow-${captureSet}-${kind}-${id}-${shot.width}.webp`) throw new Error(`Invalid screenshot path: ${kind}/${id}`);
        await readFile(path.join(root, 'website', shot.src));
      }
    }
  }
  for (const { id } of languages) await readFile(path.join(root, 'website', shareImagePath(id)));
  const guideLanguages = languages.filter(language => language.id in tutorialContent.locales);
  for (const [slug, guide] of Object.entries(tutorialContent.guides)) {
    if (!/^[a-z0-9]+(?:-[a-z0-9]+)*$/.test(slug) || !/^[a-zA-Z0-9-]+\.(mkv|mov|mp4)$/.test(guide.sample)) {
      throw new Error(`Invalid tutorial source: ${slug}`);
    }
    await readFile(path.join(root, 'website/assets/tutorials', guide.sample));
    const guideVersion = guide.captureVersion ?? tutorialContent.captureVersion;
    if (!/^\d+\.\d+\.\d+$/.test(guideVersion)) throw new Error(`Invalid capture version: ${slug}`);
    for (const { id } of guideLanguages) {
      const { media } = guide[id];
      const imagePath = `assets/tutorials/v${guideVersion.replaceAll('.', '')}-${guide.capture}-${id}.webp`;
      if (media.src !== imagePath || !Number.isSafeInteger(media.width) || media.width <= 0
          || !Number.isSafeInteger(media.height) || media.height <= 0) {
        throw new Error(`Invalid tutorial screenshot: ${slug}/${id}`);
      }
      if (media.compact && (media.compact.src !== imagePath.replace('.webp', '-660.webp') || media.compact.width !== 660)) {
        throw new Error(`Invalid compact tutorial screenshot: ${slug}/${id}`);
      }
      for (const image of [media, media.compact].filter(Boolean)) {
        const hash = createHash('sha256').update(await readFile(path.join(root, 'website', image.src))).digest('hex');
        if (hash !== image.sha256) throw new Error(`Changed tutorial screenshot: ${image.src}`);
      }
    }
  }
  await rm(output, { recursive: true, force: true });
  await mkdir(output, { recursive: true });
  // Publish only what a visitor can request. The capture masters listed in
  // screenshots.json stay in the repository as provenance and as inputs for the
  // social-card scripts, but no page links to them, so shipping them would add
  // roughly 13 MB of unreachable payload to every deploy. Everything under
  // assets/screens, assets/tutorials and the shared artwork is still copied.
  const websiteRoot = path.join(root, 'website');
  const masterSources = new Set(Object.values(captures)
    .flatMap(localized => Object.values(localized).map(shot => shot.src)));
  const masterExtras = [/^assets\/mp4flow-working-screen.*\.png$/,
    /^assets\/mp4flow-app-icon\.png$/, /^assets\/social-preview\.jpg$/];
  const isMaster = source => {
    const relative = path.relative(websiteRoot, source).split(path.sep).join('/');
    return masterSources.has(relative) || masterExtras.some(pattern => pattern.test(relative));
  };
  await cp(path.join(websiteRoot, 'assets'), path.join(output, 'assets'), { recursive: true, filter: source => !isMaster(source) });
  for (const name of ['app.js', 'styles.css', 'robots.txt']) await cp(path.join(root, 'website', name), path.join(output, name));
  for (const language of languages) {
    const dir = path.join(output, localePath(language.id));
    await mkdir(dir, { recursive: true });
    await writeFile(path.join(dir, 'index.html'), renderPage(template, language, catalogs[language.id], screenshots, assetVersions));
  }
  // Keep shared /en/ links working, with the root English page as canonical.
  const english = languages.find(language => language.id === 'en');
  await mkdir(path.join(output, 'en'), { recursive: true });
  await writeFile(path.join(output, 'en/index.html'), renderPage(template, english, catalogs.en, screenshots, assetVersions, 'en/'));
  const sitemapGroup = (editions, route) => editions.map(language => {
    const alternates = [...editions, { locale: 'x-default', id: 'en' }];
    return `  <url><loc>${siteURL}${route(language.id)}</loc>\n${alternates.map(a => `    <xhtml:link rel="alternate" hreflang="${a.locale}" href="${siteURL}${route(a.id)}" />`).join('\n')}\n  </url>`;
  });
  const entries = sitemapGroup(languages, localePath);
  for (const [slug, guide] of Object.entries(tutorialContent.guides)) {
    for (const language of guideLanguages) {
      const directory = path.join(output, guidePath(slug, language.id));
      const media = guide[language.id].media;
      await mkdir(directory, { recursive: true });
      await writeFile(path.join(directory, 'index.html'), renderGuide({
        slug, language, languages, siteURL, styles, siteCopy: catalogs[language.id], media
      }));
    }
    entries.push(...sitemapGroup(guideLanguages, id => guidePath(slug, id)));
  }
  const sitemap = `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">\n${entries.join('\n')}\n</urlset>\n`;
  await writeFile(path.join(output, 'sitemap.xml'), sitemap);
  return output;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  console.log(`Built seven language pages: ${await buildSite()}`);
}
