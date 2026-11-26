// 清单 / 语言包一致性检查：node --test tests/*.test.mjs
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import test from 'node:test';
import assert from 'node:assert/strict';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const manifest = JSON.parse(readFileSync(join(root, 'action.json'), 'utf8'));
const locales = Object.fromEntries(
  ['zh-CN', 'en'].map((lang) => [
    lang,
    JSON.parse(readFileSync(join(root, 'locales', `${lang}.json`), 'utf8')),
  ]),
);

function luaFiles(dir = root, out = []) {
  for (const name of readdirSync(dir)) {
    if (['tests', 'tools', '.git', 'locales'].includes(name)) continue;
    const path = join(dir, name);
    if (statSync(path).isDirectory()) luaFiles(path, out);
    else if (name.endsWith('.lua')) out.push(path);
  }
  return out;
}

function referencedKeys() {
  const keys = new Set();
  if (manifest.display?.key) keys.add(manifest.display.key);
  for (const page of manifest.settings?.pages ?? []) {
    if (page.label_key) keys.add(page.label_key);
  }
  for (const menu of manifest.menus ?? []) {
    if (menu.label_key) keys.add(menu.label_key);
  }
  for (const spec of Object.values(manifest.options ?? {})) {
    if (spec.label_key) keys.add(spec.label_key);
    if (spec.help_key) keys.add(spec.help_key);
  }
  for (const file of luaFiles()) {
    const source = readFileSync(file, 'utf8');
    for (const match of source.matchAll(/ctx\.t\(\s*["']([^"']+)["']/g)) {
      keys.add(match[1]);
    }
    for (const match of source.matchAll(/fail\(\s*"[^"]+",\s*"([^"]+)"/g)) {
      keys.add(match[1]);
    }
  }
  return [...keys].sort();
}

test('manifest 是 v2、ID/版本合法且面向三平台', () => {
  assert.equal(manifest.schema, 'moni-action-v2');
  assert.match(manifest.id, /^[0-9a-f]{32}$/);
  assert.match(manifest.version, /^\d+\.\d+\.\d+$/);
  assert.equal(manifest.type, 'script');
  assert.equal(manifest.entry, 'main.lua');
  assert.deepEqual(manifest.compat.platforms, ['windows', 'macos', 'linux']);
  assert.deepEqual(manifest.compat.arch, ['any']);
  assert.deepEqual(manifest.applies_to, []);
});

test('打开白名单覆盖全部默认引擎域名且 allow_option 指向 engines', () => {
  const engines = manifest.options.engines.default;
  assert.equal(manifest.open.allow_option, 'engines');
  assert.equal(manifest.options.engines.type, 'records');
  assert.equal(manifest.options.engines.fields.url.type, 'string');
  assert.ok(manifest.permissions.includes('open.url'));
  for (const row of engines) {
    const url = new URL(row.url);
    assert.equal(url.protocol, 'https:');
    assert.ok(
      manifest.open.allow.includes(url.host),
      `open.allow 缺少 ${url.host}`,
    );
  }
});

test('默认 9 条引擎名称唯一、模板带占位符且 Lua 默认值与清单一致', () => {
  const engines = manifest.options.engines.default;
  assert.equal(engines.length, 9);
  assert.equal(new Set(engines.map((row) => row.name)).size, engines.length);
  const lua = readFileSync(join(root, 'lib', 'engines.lua'), 'utf8');
  for (const row of engines) {
    assert.ok(row.url.includes('{关键词}'), `${row.name} 缺少占位符`);
    assert.ok(lua.includes(`name = "${row.name}"`), `lib/engines.lua 缺少 ${row.name}`);
  }
});

test('右键菜单与权限声明完整', () => {
  assert.equal(manifest.menus.length, 1);
  assert.equal(manifest.menus[0].id, 'defaults');
  assert.ok(manifest.menus[0].label_key);
  for (const permission of [
    'clipboard.read',
    'clipboard.write',
    'screen.capture',
    'ocr.run',
    'ui.form',
    'store',
    'open.url',
    'notify',
  ]) {
    assert.ok(manifest.permissions.includes(permission), `缺少权限 ${permission}`);
  }
});

test('清单与脚本引用的文案在两种语言里都存在', () => {
  const keys = referencedKeys();
  for (const lang of ['zh-CN', 'en']) {
    const missing = keys.filter((key) => !(key in locales[lang]));
    assert.deepEqual(missing, [], `${lang} 缺少文案：${missing.join(', ')}`);
  }
});

test('两种语言的键集合一致', () => {
  const zh = Object.keys(locales['zh-CN']).sort();
  const en = Object.keys(locales.en).sort();
  assert.deepEqual(zh, en);
});

test('选项默认值落在声明范围内', () => {
  for (const [name, spec] of Object.entries(manifest.options ?? {})) {
    if (spec.type === 'integer' || spec.type === 'number') {
      assert.ok(spec.default >= spec.min && spec.default <= spec.max, `${name} 默认值越界`);
    }
    if (spec.type === 'enum') {
      assert.ok(spec.values.includes(spec.default), `${name} 默认值不在枚举内`);
    }
  }
});
