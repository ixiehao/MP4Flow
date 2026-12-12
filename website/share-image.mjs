const escape = value => String(value).replace(/[&<>"']/g, char => ({
  '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
})[char]);

export const shareImagePath = id => `assets/share-${id}.png`;

export function shareImageMeta(siteURL, id, alt) {
  const image = siteURL + shareImagePath(id);
  return [
    ['property', 'og:image', image],
    ['property', 'og:image:type', 'image/png'],
    ['property', 'og:image:width', '1200'],
    ['property', 'og:image:height', '630'],
    ['property', 'og:image:alt', alt],
    ['name', 'twitter:card', 'summary_large_image'],
    ['name', 'twitter:image', image],
    ['name', 'twitter:image:alt', alt]
  ].map(([kind, key, value]) => `<meta ${kind}="${key}" content="${escape(value)}" />`).join('\n    ');
}
