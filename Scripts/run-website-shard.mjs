import { spawnSync } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const [browser, shard, workers, mode, ...extra] = process.argv.slice(2);
const match = /^(\d+)\/(\d+)$/.exec(shard || '');
const index = Number(match?.[1]);
const total = Number(match?.[2]);
const workerCount = Number(workers);
if (!['chromium', 'webkit'].includes(browser) || !match || !Number.isSafeInteger(index) || !Number.isSafeInteger(total) || index < 1 || index > total || !Number.isSafeInteger(workerCount) || workerCount < 1 || (mode && mode !== '--list') || extra.length) {
  throw Error('Usage: node Scripts/run-website-shard.mjs <chromium|webkit> <index/total> <workers> [--list]');
}

const root = fileURLToPath(new URL('..', import.meta.url));
const cli = fileURLToPath(new URL('../node_modules/playwright/cli.js', import.meta.url));
const projectArgs = ['test', `--project=${browser}`];

function listTests(extraArgs) {
  const result = spawnSync(process.execPath, [cli, ...projectArgs, '--list', '--reporter=list', ...extraArgs], { cwd: root, encoding: 'utf8' });
  if (result.error) throw result.error;
  if (result.status !== 0) throw Error(result.stderr || result.stdout || 'Playwright test discovery failed');
  const lines = result.stdout.split(/\r?\n/).map(line => line.trim());
  const tests = lines.filter(line => line.startsWith(`[${browser}] › `));
  const summary = lines.find(line => /^Total: \d+ tests? in /.test(line));
  const count = Number(summary?.match(/^Total: (\d+)/)?.[1]);
  if (!tests.length || tests.length !== count || new Set(tests).size !== tests.length) {
    throw Error('Could not read a complete, unique Playwright test list');
  }
  return { tests, output: result.stdout };
}

// The native count-based shards group the expensive guide and interaction cases together.
// Distributing the ordered inventory round-robin spreads every case category across jobs.
const allTests = listTests([]).tests;
const selected = allTests.filter((_, position) => position % total === index - 1);
if (!selected.length) throw Error(`No tests assigned to ${browser} shard ${shard}`);
const directory = mkdtempSync(join(tmpdir(), 'mp4flow-website-shard-'));
try {
  const file = join(directory, 'tests.txt');
  writeFileSync(file, selected.join('\n') + '\n');
  const selectionArgs = [`--test-list=${file}`];
  const preview = listTests(selectionArgs);
  const expected = new Set(selected);
  if (preview.tests.length !== selected.length || preview.tests.some(test => !expected.has(test))) {
    throw Error(`Playwright resolved a different test list for ${browser} shard ${shard}`);
  }
  if (mode === '--list') {
    process.stdout.write(preview.output);
  } else {
    const result = spawnSync(process.execPath, [cli, ...projectArgs, ...selectionArgs, `--workers=${workerCount}`], { cwd: root, stdio: 'inherit' });
    if (result.error) throw result.error;
    process.exitCode = result.status ?? 1;
  }
} finally {
  rmSync(directory, { recursive: true, force: true });
}
