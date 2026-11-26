#!/usr/bin/env node
// 逐个重放 tests/fixtures*.json。
// devtools 在 expect 校验通过后仍会因动作返回失败而退出 1（A101/A418 这类预期失败），
// 所以这里对 expect.ok === false 的用例改为检查 envelope 的 code，并把
// "fixtures.expect ..." 视为真正的断言失败。
import { readFileSync, readdirSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const argIndex = process.argv.indexOf('--devtools');
const devtools =
  argIndex > 0 ? process.argv[argIndex + 1] : process.env.MONI_ACTIONS_DEVTOOLS || 'moni-actions-devtools';

const fixtures = readdirSync(join(root, 'tests'))
  .filter((name) => name.startsWith('fixtures') && name.endsWith('.json'))
  .sort();

let failed = 0;
for (const name of fixtures) {
  const path = join(root, 'tests', name);
  const fixture = JSON.parse(readFileSync(path, 'utf8'));
  const result = spawnSync(devtools, ['run', root, '--fixtures', path], { encoding: 'utf8' });
  let envelope = null;
  try {
    envelope = JSON.parse(result.stdout);
  } catch {
    envelope = null;
  }
  const expectationFailed = (result.stderr || '').includes('fixtures.expect');
  const expectedFailure =
    fixture.expect?.ok === false &&
    result.status === 1 &&
    !expectationFailed &&
    envelope?.ok === false &&
    envelope?.code === fixture.expect?.code;

  if (result.status === 0 || expectedFailure) {
    console.log(`PASS ${name}${expectedFailure ? ` (expected ${fixture.expect.code})` : ''}`);
    continue;
  }
  failed += 1;
  console.log(`FAIL ${name}`);
  console.log((result.stderr || result.stdout || '').trim());
}

process.exit(failed === 0 ? 0 : 1);
