import { appendFileSync, readFileSync } from 'node:fs';
import site from '../website-test.config.mjs';
if (!site.languages.includes('en') || new Set(site.languages).size !== site.languages.length || site.languages.some(id => !/^[a-z]{2}$/.test(id))) throw Error('Invalid website language list');
const json = JSON.stringify(site.languages);
if (process.env.GITHUB_OUTPUT) {
  const shardCount = 4;
  const shards = Array.from({ length: shardCount }, (_, index) => ({ index: index + 1, total: shardCount }));
  const lock = JSON.parse(readFileSync(new URL('../package-lock.json', import.meta.url), 'utf8'));
  const version = lock.packages['node_modules/playwright-core']?.version;
  if (!version || !/^\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?$/.test(version)) throw Error('Invalid locked Playwright version');
  const image = `mcr.microsoft.com/playwright:v${version}-noble`;
  appendFileSync(process.env.GITHUB_OUTPUT, `languages=${json}\nshards=${JSON.stringify(shards)}\nplaywright_image=${image}\n`);
} else {
  console.log(json);
}
