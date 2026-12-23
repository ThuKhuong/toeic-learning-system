// Responsive UI smoke checks in an isolated Chrome profile. API responses are
// fixtures: no request or mutation reaches the real backend.
/* global Buffer, process */
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import http from 'node:http';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const app = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const dist = path.join(app, 'dist');
const output = path.resolve(app, '../exports/ui-redesign');
fs.mkdirSync(output, { recursive: true });
const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'toeic-design-'));
const results = [], exceptions = [], networkErrors = [], mutations = [];
const delay = ms => new Promise(resolve => setTimeout(resolve, ms));
const users = [
  { user_id: 1, email: 'admin@example.com', full_name: 'Quản trị viên', role: 'ADMIN', is_active: true },
  { user_id: 2, email: 'minhanh@example.com', full_name: 'Nguyễn Minh Anh', role: 'STUDENT', is_active: true },
  { user_id: 3, email: 'hoangnam@example.com', full_name: 'Trần Hoàng Nam', role: 'STUDENT', is_active: true },
];
const tests = [
  { test_id: 1, test_name: 'ETS 2026 · Test 6', test_type: 'full_test', parts: [1,2,3,4,5,6,7], total_questions: 200, time_limit: 120, is_active: true, created_at: '2026-11-18', attempts_count: 18 },
  { test_id: 2, test_name: 'Listening · Part 1', test_type: 'part_test', parts: [1], total_questions: 6, time_limit: 10, is_active: true, created_at: '2026-11-18', attempts_count: 5 },
];
const picture = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a1ioAAAAASUVORK5CYII=';
function fixture(url) {
  const p = url.pathname;
  if (p.endsWith('/users/me')) return users[0];
  if (p.endsWith('/dashboard-stats')) return { stats: { students: 128, tests: 24, questions: 648 }, quickStats: { activeToday: 12, testsCompletedToday: 28 }, recentActivity: [{ key: 1, action: 'Hoàn thành ETS 2026 · Test 6', user: 'Nguyễn Minh Anh', time: '10 phút trước' }, { key: 2, action: 'Hoàn thành Listening · Part 1', user: 'Trần Hoàng Nam', time: '25 phút trước' }] };
  if (p.endsWith('/source-sets')) return ['ETS 2026 - Test 6', 'ETS 2026 - Test 8'];
  if (p.endsWith('/learning-reports/learners')) return { source: { database: 'toeic_learning_events_dev', mode: 'live_readonly' }, learners: [] };
  if (p.includes('/attempts/all')) return { attempts: [], total: 0 };
  if (p.endsWith('/admin/users')) return users;
  if (p.endsWith('/admin/tests')) return tests;
  if (/\/listening\/questions\/part\/[12]/.test(p)) return Array.from({length: 6}, (_, i) => ({ question_id: i + 1, part_number: 1, source_question_number: i + 1, order_in_test: i + 1, source_set: 'ETS 2026 - Test 6', image_url: picture, correct_answer: ['B','D','A'][i % 3], explanation: 'Lời thoại, bản dịch và giải thích đáp án.' }));
  if (p.endsWith('/admin/questions')) return [{ question_id: 101, part_number: 5, question_text: 'All employees must submit their reports before Friday.', source_set: 'ETS 2026 - Test 6', correct_answer: 'A', choices: ['A','B','C','D'].map(label => ({ label, text: label })) }];
  return [];
}
const server = http.createServer((req, res) => {
  const rel = decodeURIComponent(new URL(req.url, 'http://local').pathname).replace(/^\//, '');
  let file = path.resolve(dist, rel);
  if (!file.startsWith(dist + path.sep) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) file = path.join(dist, 'index.html');
  const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.json': 'application/json' };
  res.setHeader('Content-Type', types[path.extname(file)] || 'application/octet-stream');
  res.end(fs.readFileSync(file));
});
await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
const origin = `http://127.0.0.1:${server.address().port}`;
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe', ['--headless=new', '--disable-gpu', '--no-first-run', '--no-default-browser-check', '--remote-debugging-port=0', `--user-data-dir=${profile}`, 'about:blank'], { windowsHide: true, stdio: ['ignore','ignore','pipe'] });
let stderr = '', client;
chrome.stderr.on('data', chunk => { stderr += chunk; });
const closed = new Promise(resolve => chrome.once('exit', resolve));
async function connect(url) {
  const ws = new WebSocket(url);
  await new Promise((resolve, reject) => { ws.addEventListener('open', resolve, { once: true }); ws.addEventListener('error', reject, { once: true }); });
  let next = 0; const pending = new Map(); const handlers = [];
  ws.addEventListener('message', event => { const message = JSON.parse(event.data); if (message.id) { const p = pending.get(message.id); pending.delete(message.id); clearTimeout(p?.timer); if (message.error) p?.reject(Error(message.error.message)); else p?.resolve(message.result); } else for (const fn of handlers) fn(message); });
  return { send(method, params = {}) { return new Promise((resolve, reject) => { const id = ++next; const timer = setTimeout(() => { pending.delete(id); reject(Error(`CDP timeout: ${method}`)); }, 15000); pending.set(id, {resolve,reject,timer}); ws.send(JSON.stringify({id,method,params})); }); }, on(fn) { handlers.push(fn); }, close() { ws.close(); } };
}
async function evaluate(expression) {
  const result = await client.send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true });
  if (result.exceptionDetails) throw Error(result.exceptionDetails.exception?.description || result.exceptionDetails.text);
  return result.result.value;
}
async function wait(expression) {
  const deadline = Date.now() + 15000;
  while (Date.now() < deadline) { if (await evaluate(expression)) return; await delay(100); }
  throw Error(`UI timeout: ${expression}`);
}
async function click(text) {
  await evaluate(`(()=>{const e=[...document.querySelectorAll('button')].find(b=>b.textContent.trim()===${JSON.stringify(text)});if(!e)throw Error('Button not found: '+${JSON.stringify(text)});e.click();})()`);
  await delay(350);
}
async function screenshot(name) {
  const { data } = await client.send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: false });
  fs.writeFileSync(path.join(output, `${name}.png`), Buffer.from(data, 'base64'));
}
try {
  const deadline = Date.now() + 12000;
  while (!stderr.includes('DevTools listening on ') && Date.now() < deadline) await delay(100);
  const browserUrl = stderr.match(/DevTools listening on (ws:\/\/[^\s]+)/)?.[1];
  assert.ok(browserUrl, 'Chrome must expose a debug endpoint');
  const endpoint = new URL(browserUrl);
  const targets = await (await fetch(`http://${endpoint.host}/json/list`)).json();
  client = await connect(targets.find(t => t.type === 'page').webSocketDebuggerUrl);
  client.on(message => {
    if (message.method === 'Runtime.exceptionThrown') exceptions.push(message.params.exceptionDetails.exception?.description || message.params.exceptionDetails.text);
    if (message.method === 'Fetch.requestPaused') void (async () => {
      const { requestId, request } = message.params; const url = new URL(request.url);
      if (url.origin === origin) { await client.send('Fetch.continueRequest', { requestId }); return; }
      if (!['GET','OPTIONS'].includes(request.method)) mutations.push({method:request.method,path:url.pathname});
      await client.send('Fetch.fulfillRequest', { requestId, responseCode: request.method === 'OPTIONS' ? 204 : 200, responseHeaders: [{name:'Access-Control-Allow-Origin',value:origin},{name:'Access-Control-Allow-Headers',value:'authorization,content-type'},{name:'Access-Control-Allow-Methods',value:'GET,OPTIONS'},{name:'Content-Type',value:'application/json'}], body: Buffer.from(JSON.stringify(fixture(url))).toString('base64') });
    })().catch(error => { if (!error.message.includes('Invalid InterceptionId')) networkErrors.push(error.message); });
  });
  await client.send('Page.enable'); await client.send('Runtime.enable');
  await client.send('Fetch.enable', {patterns:[{urlPattern:'http*'}]});
  await client.send('Page.addScriptToEvaluateOnNewDocument', { source: `if(location.origin===${JSON.stringify(origin)}){localStorage.setItem('adminToken','UI_TEST_ONLY');localStorage.setItem('adminUser',JSON.stringify(${JSON.stringify(users[0])}));}` });
  for (const [width, label] of [[1440,'desktop'],[834,'tablet'],[390,'mobile'],[320,'small-mobile']]) {
    const height = width === 320 ? 720 : width === 390 ? 844 : 1000;
    await client.send('Emulation.setDeviceMetricsOverride', {width,height,deviceScaleFactor:1,mobile:false});
    for (const route of ['/', '/listening', '/questions', '/tests', '/users', '/test-attempts', '/learning-assessment', '/login']) {
      await client.send('Page.navigate', {url:origin+route});
      await wait(`document.querySelector('h1') !== null`); await delay(350);
      const layout = await evaluate(`({title:document.querySelector('h1')?.textContent,width:innerWidth,scroll:document.documentElement.scrollWidth,body:document.body.innerText.length})`);
      assert.ok(layout.body > 80, `${label} ${route} must render`);
      assert.ok(layout.scroll <= layout.width + 1, `${label} ${route} overflows: ${JSON.stringify(layout)}`);
      results.push({viewport:label,route,...layout,passed:true});
      if (route === '/' || route === '/listening' || route === '/login') await screenshot(`${label}-${route === '/' ? 'overview' : route.slice(1)}`);
      if (route === '/listening') {
        if (width < 992) {
          await evaluate(`document.querySelector('[aria-label="Đóng mở menu"]').click()`);
          await wait(`document.querySelector('.ant-drawer-open') !== null`);
          await evaluate(`document.querySelector('.ant-drawer-close').click()`); await delay(300);
        }
        await click('Nhập câu hỏi Part 1'); await wait(`document.querySelector('.quick-import .ant-modal-body') !== null`);
        const bounds = await evaluate(`(()=>{const e=document.querySelector('.quick-import .ant-modal-content').getBoundingClientRect();return {left:e.left,right:e.right,bottom:e.bottom};})()`);
        assert.ok(bounds.left >= 0 && bounds.right <= width + 1 && bounds.bottom <= height, `Import modal must fit ${label}`);
        await screenshot(`${label}-import`);
        await evaluate(`(()=>{const input=document.querySelector('.quick-import input[type="file"]');const files=new DataTransfer();for(let i=1;i<=25;i++)files.items.add(new File(['UI fixture'],i+'.png',{type:'image/png'}));input.files=files.files;input.dispatchEvent(new Event('change',{bubbles:true}));})()`);
        await wait(`document.querySelectorAll('.quick-import .ant-upload-list-item').length === 25`);
        const footer = await evaluate(`(()=>{const r=document.querySelector('.quick-import .ant-modal-footer').getBoundingClientRect();return {top:r.top,bottom:r.bottom};})()`);
        assert.ok(footer.top >= 0 && footer.bottom <= height, `Import actions must remain visible with 25 files on ${label}`);
        results.push({viewport:label,route:'import/long-file-list',passed:true});
        await click('Tạo bộ đề nguồn'); await click('Tạo và chọn');
        await wait(`document.querySelector('.ant-form-item-explain-error') !== null`);
        await evaluate(`(()=>{const input=[...document.querySelectorAll('.ant-modal input')].find(e=>e.placeholder==='Ví dụ: ETS 2026 - Test 9');Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(input,'ETS 2026 - Test 9');input.dispatchEvent(new Event('input',{bubbles:true}));})()`);
        await delay(100); await click('Tạo và chọn');
        await wait(`document.querySelector('#source-set-1')?.value === 'ETS 2026 - Test 9'`);
        results.push({viewport:label,route:'import/create-source',passed:true});
      }
    }
  }
  assert.deepEqual(exceptions, [], 'No uncaught browser exceptions');
  assert.deepEqual(networkErrors, [], 'No interception failures');
  assert.deepEqual(mutations, [], 'UI checks must not send mutations');
  console.log(`PASS: ${results.length} responsive route and interaction checks; no backend requests or mutations.`);
} catch (error) {
  results.push({passed:false,error:error.stack}); console.error(error.stack); process.exitCode=1;
  if(client) await screenshot('failure').catch(()=>{});
} finally {
  fs.writeFileSync(path.join(output,'checks.json'), JSON.stringify({fixture_data:true,results,exceptions,networkErrors,mutations},null,2));
  client?.close(); chrome.kill(); await Promise.race([closed,delay(3000)]);
  await new Promise(resolve => server.close(resolve));
  // Only remove the unique temporary Chrome profile created by this run.
  assert.equal(path.dirname(path.resolve(profile)), path.resolve(os.tmpdir()));
  assert.ok(path.basename(profile).startsWith('toeic-design-'));
  fs.rmSync(profile,{recursive:true,force:true,maxRetries:3,retryDelay:200});
}
