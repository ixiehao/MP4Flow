const escape = value => String(value).replace(/[&<>"']/g, char => ({
  '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
})[char]);

// JPEG, not WebP: the card is only ever fetched by social unfurl crawlers, and
// Facebook and LinkedIn still ignore WebP for og:image. JPEG is read by every
// service and keeps the card near 80 KB instead of the 380 KB PNG it replaced.
export const shareImagePath = id => `assets/share-${id}.jpg`;

export function shareImageMeta(siteURL, id, alt) {
  const image = siteURL + shareImagePath(id);
  return [
    ['property', 'og:image', image],
    ['property', 'og:image:type', 'image/jpeg'],
    ['property', 'og:image:width', '1200'],
    ['property', 'og:image:height', '630'],
    ['property', 'og:image:alt', alt],
    ['name', 'twitter:card', 'summary_large_image'],
    ['name', 'twitter:image', image],
    ['name', 'twitter:image:alt', alt]
  ].map(([kind, key, value]) => `<meta ${kind}="${key}" content="${escape(value)}" />`).join('\n    ');
}
