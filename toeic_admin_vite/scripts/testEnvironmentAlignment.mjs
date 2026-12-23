// In-memory session and Axios-adapter tests. Never create content in PostgreSQL.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createServer, loadEnv } from 'vite';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { alignAdminSession } from '../src/services/adminSessionRealm.js';
const storage = initial => {
  const values = new Map(Object.entries(initial));
  return { getItem: k => values.get(k) ?? null, setItem: (k, v) => values.set(k, v), removeItem: k => values.delete(k) };
};
const dev = 'http://localhost:3000/api';

test('unknown/source session cannot become a dev account; unrelated preferences survive', () => {
  for (const previous of [undefined, 'http://localhost:3001/api']) {
    const s = storage({ ...(previous ? { adminApiRealm: previous } : {}), adminToken: 'RAM_ONLY', adminUser: 'RAM_ONLY', preference: 'keep' });
    alignAdminSession(s, dev);
    assert.equal(s.getItem('adminToken'), null); assert.equal(s.getItem('adminUser'), null);
    assert.equal(s.getItem('preference'), 'keep'); assert.equal(s.getItem('adminApiRealm'), dev);
  }
});

test('same dev realm preserves login; switching another tab backend invalidates its old session', () => {
  const s = storage({ adminApiRealm: dev, adminToken: 'RAM_ONLY', adminUser: 'RAM_ONLY' });
  alignAdminSession(s, dev); assert.equal(s.getItem('adminToken'), 'RAM_ONLY');
  alignAdminSession(s, 'http://localhost:3001/api'); assert.equal(s.getItem('adminToken'), null);
});

test('Vite resolves admin environment to 3000; create/edit/publish use the shared API', async () => {
  const local = storage({}), session = storage({});
  globalThis.localStorage = local; globalThis.sessionStorage = session;
  assert.equal(loadEnv('development', process.cwd()).VITE_API_URL, dev);
  const vite = await createServer({ configFile: false, plugins: [], cacheDir: fs.mkdtempSync(path.join(os.tmpdir(), 'toeic-env-vite-')),
    optimizeDeps: { noDiscovery: true, entries: [] }, server: { middlewareMode: true, hmr: false }, appType: 'custom' });
  try {
    const { default: api } = await vite.ssrLoadModule('/src/services/api.js');
    const { testsService } = await vite.ssrLoadModule('/src/services/index.js');
    assert.equal(api.defaults.baseURL, dev);
    const calls = [];
    api.defaults.adapter = async config => {
      calls.push({ url: api.getUri(config), method: config.method, body: JSON.parse(config.data), auth: config.headers.Authorization });
      return { data: { ok: true }, status: 200, statusText: 'OK', headers: {}, config };
    };
    local.setItem('adminToken', 'CURRENT_DEV_MEMORY_ONLY');
    await testsService.create({ test_name: 'RAM_ONLY', publication_status: 'draft', is_active: false });
    await testsService.update(18, { description: 'RAM_ONLY' });
    await testsService.update(18, { publication_status: 'published', is_active: true });
    assert.deepEqual(calls.map(c => [c.method, c.url]), [
      ['post', `${dev}/admin/tests`], ['put', `${dev}/admin/tests/18`], ['put', `${dev}/admin/tests/18`],
    ]);
    assert.ok(calls.every(c => c.auth === 'Bearer CURRENT_DEV_MEMORY_ONLY'));
    assert.equal(calls[2].body.publication_status, 'published'); assert.equal(calls[2].body.is_active, true);
    local.setItem('adminApiRealm', 'http://localhost:3001/api'); local.setItem('adminToken', 'SOURCE_MEMORY_ONLY');
    await testsService.update(18, { is_active: false });
    assert.equal(calls.at(-1).auth, undefined);
  } finally { await vite.close(); delete globalThis.localStorage; delete globalThis.sessionStorage; }
});
