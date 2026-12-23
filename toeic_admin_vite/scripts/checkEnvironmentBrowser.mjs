// Live Vite/real dev GETs. All mutations are intercepted before they can reach a server.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawn } from 'node:child_process';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
const backendRequire = createRequire(new URL('../../toeic_be/package.json', import.meta.url));
const origin = 'http://localhost:5173', base = 'http://localhost:3000/api';
const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'toeic-env-browser-'));
const output = path.resolve('../toeic-ai/reports/database_consolidation/browser_' + new Date().toISOString().replace(/[:.]/g, '-'));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe', ['--headless=new', '--disable-gpu', '--no-first-run',
  '--no-default-browser-check', '--remote-debugging-port=0', `--user-data-dir=${profile}`, 'about:blank'], { windowsHide: true, stdio: ['ignore', 'ignore', 'pipe'] });
let stderr = '', socket, counter = 0;
chrome.stderr.on('data', b => { stderr += b; });
const pending = new Map(), mutations = [], checks = [], unexpected = [];
const sleep = ms => new Promise(r => setTimeout(r, ms));
function send(method, params = {}) {
  return new Promise((resolve, reject) => { const id = ++counter; const timer = setTimeout(() => { pending.delete(id); reject(Error('CDP timeout ' + method)); }, 20000);
    pending.set(id, { resolve, reject, timer }); socket.send(JSON.stringify({ id, method, params })); });
}
async function evaluate(expression) {
  const r = await send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true });
  if (r.exceptionDetails) throw Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text);
  return r.result.value;
}
try {
  const active = path.join(profile, 'DevToolsActivePort'), deadline = Date.now() + 20000;
  while (!fs.existsSync(active) && Date.now() < deadline) { if (chrome.exitCode !== null) throw Error(stderr.slice(-500)); await sleep(100); }
  const port = fs.readFileSync(active, 'utf8').split('\n')[0];
  const tabs = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
  socket = new WebSocket(tabs.find(t => t.type === 'page').webSocketDebuggerUrl);
  await new Promise((r, j) => { socket.addEventListener('open', r, { once: true }); socket.addEventListener('error', j, { once: true }); });
  socket.addEventListener('message', e => {
    const m = JSON.parse(e.data);
    if (m.id) { const p = pending.get(m.id); if (p) { pending.delete(m.id); clearTimeout(p.timer); m.error ? p.reject(Error(m.error.message)) : p.resolve(m.result); } }
    else if (m.method === 'Fetch.requestPaused') void (async () => {
      const { request, requestId } = m.params, url = new URL(request.url);
      if (url.port === '3001') { unexpected.push('Source API request blocked'); await send('Fetch.failRequest', { requestId, errorReason: 'BlockedByClient' }); return; }
      if (!['GET', 'HEAD', 'OPTIONS'].includes(request.method)) {
        mutations.push({ method: request.method, url: request.url, authorization_present: !!request.headers.Authorization,
          publication_status: JSON.parse(request.postData || '{}').publication_status || null });
        await send('Fetch.fulfillRequest', { requestId, responseCode: 200, responseHeaders: [
          { name: 'Content-Type', value: 'application/json' }, { name: 'Access-Control-Allow-Origin', value: origin },
          { name: 'Access-Control-Allow-Headers', value: 'authorization,content-type' },
        ], body: Buffer.from(JSON.stringify({ route_check_only: true })).toString('base64') }); return;
      }
      if (request.method === 'OPTIONS' || ['/api', '/api/tests'].includes(url.pathname) || url.pathname.startsWith('/api/admin/learning-reports/')) { await send('Fetch.continueRequest', { requestId }); return; }
      unexpected.push(`Unexpected API read blocked: ${url.pathname}`); await send('Fetch.failRequest', { requestId, errorReason: 'BlockedByClient' });
    })().catch(e => unexpected.push(e.message));
  });
  await send('Page.enable'); await send('Runtime.enable');
  await send('Fetch.enable', { patterns: [{ urlPattern: '*://localhost:3001/*' }, { urlPattern: '*://localhost:3000/*' }] });
  const seed = await send('Page.addScriptToEvaluateOnNewDocument', { source: `if(location.origin===${JSON.stringify(origin)}){localStorage.setItem('adminApiRealm','http://localhost:3001/api');localStorage.setItem('adminToken','RAM_SOURCE_ONLY');localStorage.setItem('adminUser','{}');}` });
  await send('Page.navigate', { url: origin + '/login' });
  const end = Date.now() + 20000;
  while (Date.now() < end && !await evaluate(`Boolean(document.querySelector('input[autocomplete="username"]'))`)) await sleep(100);
  await evaluate(`(async()=>{const m=await import('/src/services/api.js');window.envCheckApi=m.default;window.envCheckServices=(await import('/src/services/index.js')).testsService;return true})()`);
  assert.equal(await evaluate('window.envCheckApi.defaults.baseURL'), base); checks.push('live_browser_API_3000');
  assert.equal(await evaluate(`localStorage.getItem('adminToken')`), null); checks.push('source_session_removed_before_dev_requests');
  const context = await evaluate(`fetch(window.envCheckApi.defaults.baseURL).then(r=>r.json()).then(d=>d.learning_events)`);
  assert.equal(context.database, 'toeic_learning_system'); assert.equal(context.pilot_ready, true); checks.push('live_API_reports_marked_dev_ready');
  const catalog = await evaluate(`window.envCheckApi.get('/tests').then(rows=>rows.map(t=>({test_id:t.test_id,test_name:t.test_name,publication_status:t.publication_status})))`);
  const backend = await (await fetch(base + '/tests')).json();
  assert.deepEqual(catalog, backend.map(t=>({test_id:t.test_id,test_name:t.test_name,publication_status:t.publication_status})));
  assert.equal(catalog.length,7);checks.push('browser_catalog_matches_live_canonical_backend_7_tests');
  assert.ok(catalog.length > 0);
  await evaluate(`localStorage.setItem('adminToken','RAM_DEV_ROUTING_ONLY')`);
  const id = catalog[0].test_id, name = catalog[0].test_name;
  await evaluate(`window.envCheckServices.create({test_name:${JSON.stringify(name)},publication_status:'draft',is_active:false})`);
  await evaluate(`window.envCheckServices.update(${id},{test_name:${JSON.stringify(name)}})`);
  await evaluate(`window.envCheckServices.update(${id},{publication_status:'published',is_active:true})`);
  assert.deepEqual(mutations.map(r => [r.method, r.url]), [['POST', base + '/admin/tests'], ['PUT', base + '/admin/tests/' + id], ['PUT', base + '/admin/tests/' + id]]);
  assert.ok(mutations.every(r => r.authorization_present)); checks.push('create_edit_publish_routed_to_3000_and_intercepted_without_DB_writes');
  assert.deepEqual(unexpected, []); checks.push('no_source_API_or_unexpected_reads');
  // Real report UI + authenticated live reads in a fresh disposable browser profile.
  // Token is short-lived, never printed, never stored in report artifacts.
  const env = backendRequire('dotenv').parse(fs.readFileSync('../toeic_be/.env'));
  const token = backendRequire('jsonwebtoken').sign({ user_id: 4, role: 'ADMIN' }, env.JWT_SECRET || 'secret123', { expiresIn:'2m' });
  await send('Page.removeScriptToEvaluateOnNewDocument', { identifier: seed.identifier });
  await evaluate(`localStorage.setItem('adminToken',${JSON.stringify(token)});localStorage.setItem('adminUser',JSON.stringify({user_id:4,role:'ADMIN'}))`);
  await send('Page.navigate', { url: origin + '/learning-assessment' });
  const readyDeadline = Date.now()+20000;
  while(Date.now()<readyDeadline && !await evaluate(`Boolean(document.querySelector('[data-testid="parts-table"]'))`)) await sleep(100);
  const liveText = await evaluate('document.body.innerText');
  assert.ok(liveText.includes('toeic_learning_system'));
  for(let p=1;p<=7;p++)assert.ok(liveText.includes('Part '+p));
  assert.ok(!await evaluate(`Boolean(document.querySelector('[data-testid="report-error"]'))`));
  const previous=await evaluate(`document.querySelector('[data-testid="report-identity"]').innerText`);
  await sleep(11000);
  const next=await evaluate(`document.querySelector('[data-testid="report-identity"]').innerText`);
  assert.notEqual(previous,next);checks.push('authenticated_live_report_UI_7_parts_and_real_polling');
  assert.deepEqual(unexpected, []);
  fs.mkdirSync(output, { recursive: true });
  fs.writeFileSync(path.join(output, 'results.json'), JSON.stringify({ checked_at: new Date().toISOString(), origin, base, context, catalog, checks,
    intercepted_mutations: mutations, database_mutation_requests_sent: 0, learner_or_test_records_created: 0 }, null, 2) + '\n', { flag: 'wx' });
  console.log(JSON.stringify({ checks: checks.length, passed: true, output }));
} finally {
  socket?.close(); chrome.kill();
  for (const p of pending.values()) clearTimeout(p.timer);
}
