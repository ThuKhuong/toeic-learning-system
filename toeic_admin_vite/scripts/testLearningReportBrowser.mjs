// Real headless Chrome; API responses intercepted in memory. No database access.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import http from 'node:http';
import { spawn } from 'node:child_process';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import assert from 'node:assert/strict';
const require=createRequire(import.meta.url);
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'../..');
const {buildAdminReport}=require(path.join(root,'toeic_be/src/modules/ai/adminLearningReport'));
const dist=path.join(root,'toeic_admin_vite/dist');
const output=fs.mkdtempSync(path.join(os.tmpdir(),'toeic-report-check-'));
const profile=fs.mkdtempSync(path.join(os.tmpdir(),'toeic-report-browser-'));
const source={database:'toeic_learning_system',mode:'live_readonly'};
const learners=[{user_id:1,full_name:'Memory learner A'},{user_id:2,full_name:'Memory learner B'}];
const hashes={v2:'a'.repeat(64),v3:'b'.repeat(64)};
let revision=1,fail=false;const requests=[],checks=[],errors=[];
function fixture(userId){
  const a={attempt_id:10,user_id:userId,start_time:'2026-11-18T01:00:00Z',end_time:'2026-11-18T02:00:00Z'};
  const rows=userId===1?Array.from({length:revision===1?11:12},(_,i)=>({user_id:userId,attempt_id:10,question_id:i+1,position:i+1,
    end_time:a.end_time,user_answer:'A',question_snapshot:{part_number:i===0?1:5,correct_answer:'A',question_text:'Memory '+i,
      choices:[...'ABCD'].map(choice_label=>({choice_label,choice_text:choice_label}))}})):[];
  a.question_predictions={status:'ready',version:'app_question_catalog_v1',mode:'app_observation_only',model:'lightgbm_question_catalog_v3',
    artifact_sha256:hashes.v3,as_of:a.start_time,recorded_at:'2026-11-18T01:00:01Z',questions:[{question_id:2,part:5,probability:0.6}]};
  const report=buildAdminReport(learners[userId-1],rows,userId===1?[a]:[],[],{database:source.database,as_of:`2026-11-18T03:00:${revision===1?'00':'10'}Z`},hashes,[1,5]);
  // Explicit UI-contract fixture, not an attempt or prediction written to a database.
  if(userId===1){
    const part=report.parts.find(p=>p.part===5);
    part.history_points=[
      {attempt_id:9,end_time:'2026-11-17T02:00:00Z',answered:2,correct:1,incorrect:1,unanswered:0,first_answered:2,first_correct:1,repeat_answers:0,correct_rate:0.5},
      {attempt_id:10,end_time:'2026-11-18T02:00:00Z',answered:10,correct:7,incorrect:3,unanswered:0,first_answered:10,first_correct:7,repeat_answers:0,correct_rate:0.7},
    ];
    part.trend={status:'descriptive_comparison',previous_attempt_id:9,recent_attempt_id:10,previous_rate:0.5,recent_rate:0.7,
      previous_answered:2,previous_correct:1,recent_answered:10,recent_correct:7,
      delta_percentage_points:20,method:'between_completed_attempts_first_answers',small_sample:true,
      limitation:'Chưa chuẩn hóa độ khó hai bộ đề.'};
    part.ai={...part.ai,v2_estimate:{probability:0.65,as_of:a.end_time,recorded_at:'2026-11-18T02:00:01Z',status:'experimental_unvalidated',validation_status:'not_approved'}};
    report.recommendations=[{part:2,action:'collect_evidence',title:'Làm bài để bổ sung dữ liệu',reason:'Part 2 chưa có kết quả.'}];
  }
  return report;
}
const server=http.createServer((req,res)=>{
  let file=path.resolve(dist,decodeURIComponent(new URL(req.url,'http://localhost').pathname).replace(/^\//,''));
  if(!file.startsWith(dist+path.sep)||!fs.existsSync(file)||fs.statSync(file).isDirectory())file=path.join(dist,'index.html');
  res.setHeader('Content-Type',({'.html':'text/html','.js':'text/javascript','.css':'text/css'})[path.extname(file)]||'application/octet-stream');
  res.end(fs.readFileSync(file));
});
await new Promise(r=>server.listen(0,'127.0.0.1',r));const origin=`http://127.0.0.1:${server.address().port}`;
const chrome=spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',[
  '--headless=new','--disable-gpu','--no-first-run','--no-default-browser-check','--remote-debugging-port=0',`--user-data-dir=${profile}`,'about:blank',
],{windowsHide:true,stdio:['ignore','ignore','pipe']});
let stderr='';chrome.stderr.on('data',b=>{stderr+=b;});
const sleep=ms=>new Promise(r=>setTimeout(r,ms));let client;
async function cdp(url){
  const ws=new WebSocket(url);await new Promise((r,j)=>{ws.addEventListener('open',r,{once:true});ws.addEventListener('error',j,{once:true});});
  let id=0;const pending=new Map(),handlers=[];
  ws.addEventListener('message',e=>{const m=JSON.parse(e.data);if(m.id){const p=pending.get(m.id);pending.delete(m.id);if(p){clearTimeout(p.timer);m.error?p.reject(Error(m.error.message)):p.resolve(m.result);}}else handlers.forEach(f=>f(m));});
  return {send(method,params={}){return new Promise((resolve,reject)=>{const n=++id;const timer=setTimeout(()=>{pending.delete(n);reject(Error('CDP timeout '+method));},10000);pending.set(n,{resolve,reject,timer});ws.send(JSON.stringify({id:n,method,params}));});},on(f){handlers.push(f);},close(){ws.close();}};
}
async function evaluate(expression){const r=await client.send('Runtime.evaluate',{expression,awaitPromise:true,returnByValue:true});if(r.exceptionDetails)throw Error(r.exceptionDetails.exception?.description||r.exceptionDetails.text);return r.result.value;}
async function wait(expression,ms=15000){const end=Date.now()+ms;while(Date.now()<end){if(await evaluate(`Boolean(${expression})`))return;await sleep(100);}throw Error('Timed out '+expression);}
async function check(name,fn){await fn();checks.push({name,passed:true});}
async function clickReload(){await evaluate(`(()=>{const b=[...document.querySelectorAll('button')].find(b=>b.textContent.includes('Tải lại'));b.click();})()`);}
async function selectTab(label){await evaluate(`[...document.querySelectorAll('[role="tab"]')].find(tab=>tab.textContent===${JSON.stringify(label)}).click()`);}
try{
  const active=path.join(profile,'DevToolsActivePort'),end=Date.now()+20000;
  while(!fs.existsSync(active)&&Date.now()<end){if(chrome.exitCode!==null)throw Error(stderr.slice(-500));await sleep(100);}
  const port=fs.readFileSync(active,'utf8').split('\n')[0];
  const tabs=await(await fetch(`http://127.0.0.1:${port}/json/list`)).json();
  client=await cdp(tabs.find(t=>t.type==='page').webSocketDebuggerUrl);
  client.on(m=>{if(m.method==='Runtime.exceptionThrown')errors.push('Browser runtime exception');
    if(m.method==='Fetch.requestPaused')void(async()=>{
      const {requestId,request}=m.params;const url=new URL(request.url);
      if(url.origin===origin){await client.send('Fetch.continueRequest',{requestId});return;}
      requests.push({method:request.method,path:url.pathname,authorized:!!request.headers.Authorization});
      const headers=[{name:'Access-Control-Allow-Origin',value:origin},{name:'Access-Control-Allow-Headers',value:'authorization,content-type'},{name:'Access-Control-Allow-Methods',value:'GET,OPTIONS'},{name:'Content-Type',value:'application/json'}];
      let status=200,body={};
      if(request.method==='OPTIONS')status=204;
      else if(url.pathname==='/api/admin/learning-reports/learners')body={source,learners};
      else if(/^\/api\/admin\/learning-reports\/learners\/[12]$/.test(url.pathname)){
        if(fail){status=503;body={error:'API test unavailable'};}else body=fixture(Number(url.pathname.split('/').at(-1)));
      }else if(url.pathname==='/api/admin/dashboard-stats'){
        body={stats:{students:2,tests:0,questions:0},quickStats:{activeToday:0,testsCompletedToday:0},recentActivity:[]};
      }else {status=403;body={error:'Unexpected API request blocked'};}
      await client.send('Fetch.fulfillRequest',{requestId,responseCode:status,responseHeaders:headers,body:Buffer.from(JSON.stringify(body)).toString('base64')});
    })().catch(e=>{if(!/Invalid InterceptionId|closed/.test(e.message))errors.push(e.message);});
  });
  await client.send('Page.enable');await client.send('Runtime.enable');
  await client.send('Emulation.setDeviceMetricsOverride',{width:1440,height:1100,deviceScaleFactor:1,mobile:false});
  await client.send('Fetch.enable',{patterns:[{urlPattern:'*'}]});
  await client.send('Page.addScriptToEvaluateOnNewDocument',{source:`if(location.origin===${JSON.stringify(origin)}){localStorage.setItem('adminApiRealm','http://localhost:3000/api');localStorage.setItem('adminToken','MEMORY_TEST_ONLY');localStorage.setItem('adminUser',JSON.stringify({user_id:88,full_name:'Memory administrator',role:'ADMIN'}));}`});
  await client.send('Page.navigate',{url:origin+'/learning-assessment'});
  await check('actual results show seven Parts without mixing in AI labels or probabilities',async()=>{
    await wait(`document.querySelector('[data-testid="parts-table"] tbody tr[data-row-key="7"]')`);
    const text=await evaluate('document.body.innerText');
    for(const label of ['Kết quả đã làm','Kết quả theo Part','Tỷ lệ đúng','Câu bỏ trống','Chưa trả lời','Mốc dữ liệu cập nhật'])assert.ok(text.includes(label),label);
    assert.equal(await evaluate(`document.querySelectorAll('[data-testid="parts-table"] tbody tr[data-row-key]').length`),7);
    assert.equal(await evaluate(`[...document.querySelectorAll('.report-parts-table .ant-table-thead > tr:first-child > th')].filter(th=>th.innerText.trim()).length`),4);
    assert.equal(await evaluate(`!!document.querySelector('.report-part-details')`),false);
    assert.equal(await evaluate(`!!document.querySelector('[data-testid="ai-technical-details"]')`),false);
    assert.equal(await evaluate(`!!document.querySelector('[data-testid="between-attempt-trend"]')`),false);
    assert.ok(!text.includes('65.0%'));
    assert.ok(!text.includes('snapshot riêng'));
    const shot=await client.send('Page.captureScreenshot',{format:'png',captureBeyondViewport:true});
    fs.writeFileSync(path.join(output,'report-desktop.png'),Buffer.from(shot.data,'base64'));
  });
  await check('real ten-second browser polling receives changed report without navigation',async()=>{
    revision=2;
    await wait(`document.querySelector('[data-testid="report-totals"]').innerText.includes('12')`,15000);
  });
  await check('part details show clean attempt history without confusing first-answer or trend clutter',async()=>{
    assert.equal(await evaluate(`document.querySelector('[data-testid="parts-table"]').innerText.includes('65.0%')`),false);
    await evaluate(`document.querySelector('button[aria-label="Xem chi tiết Part 5"]').click()`);
    await wait(`document.querySelector('[data-testid="history-part-5"]')`);
    const detailText=await evaluate(`document.querySelector('[data-testid="history-part-5"]').innerText`);
    for(const label of ['Lịch sử các lượt làm (2 lượt)','#9','#10','Đúng 1 / 2 câu','50.0%','Đúng 7 / 10 câu','70.0%','Bỏ trống'])assert.ok(detailText.includes(label),label);
    assert.ok(!detailText.includes('câu trả lời lần đầu'));
    assert.ok(!detailText.includes('điểm phần trăm'));
    const shot=await client.send('Page.captureScreenshot',{format:'png',captureBeyondViewport:true});
    fs.writeFileSync(path.join(output,'report-details.png'),Buffer.from(shot.data,'base64'));
  });
  await check('AI tab shows clear predictions and practice suggestions without technical clutter',async()=>{
    await selectTab('AI dự đoán');
    await wait(`document.querySelector('[data-testid="ai-predictions"]')`);
    const aiText=await evaluate(`document.querySelector('[data-testid="ai-predictions"]').innerText`);
    assert.ok(aiText.includes('65.0%'));
    assert.ok(aiText.includes('Khả năng đúng lượt tới'));
    assert.ok(aiText.includes('Đánh giá'));
    assert.ok(!aiText.includes('quy tắc so sánh các Part'));
    assert.ok(await evaluate(`document.querySelector('[data-testid="part-recommendations"]').innerText.includes('Part 2')`));
    assert.equal(await evaluate(`!!document.querySelector('[data-testid="ai-technical-details"]')`),false);
    assert.equal(await evaluate(`!!document.querySelector('[data-testid="ai-explanation"]')`),false);
    const shot=await client.send('Page.captureScreenshot',{format:'png',captureBeyondViewport:true});
    fs.writeFileSync(path.join(output,'report-ai.png'),Buffer.from(shot.data,'base64'));
    await selectTab('Kết quả đã làm');
  });
  await check('API error clears report instead of showing zeros; manual reload recovers',async()=>{
    fail=true;await clickReload();await wait(`document.querySelector('[data-testid="report-error"]')`);
    assert.equal(await evaluate(`!!document.querySelector('[data-testid="report-totals"]')`),false);
    fail=false;await clickReload();await wait(`document.querySelector('[data-testid="report-totals"]')`);
  });
  await check('selecting another learner replaces previous identity and counts',async()=>{
    await evaluate(`document.querySelector('.ant-select-selector').dispatchEvent(new MouseEvent('mousedown',{bubbles:true}))`);
    await wait(`document.querySelectorAll('.ant-select-item-option').length>=2`);
    await evaluate(`[...document.querySelectorAll('.ant-select-item-option')].find(e=>e.textContent.includes('Memory learner B')).click()`);
    await wait(`document.querySelector('.report-learner-name')?.innerText==='Memory learner B' && document.querySelectorAll('[data-testid="parts-table"] tbody tr[data-row-key]').length===7`);
    assert.ok(!(await evaluate(`document.querySelector('[data-testid="report-identity"]').innerText`)).includes('Memory learner A'));
    assert.equal(await evaluate(`document.querySelectorAll('[data-testid="parts-table"] tbody tr[data-row-key]').length`),7);
    assert.ok(!(await evaluate(`document.querySelector('[data-testid="parts-table"]').innerText`)).includes('65.0%'));
    assert.equal(await evaluate(`document.querySelectorAll('[data-testid="between-attempt-trend"]').length`),0);
  });
  await check('removed mapping and training deep links redirect; existing IndexedDB workspace is preserved',async()=>{
    const preserved={key:'CLEANUP_TEST_ONLY',events:[{review_revision:1,review_notes:'Browser fixture only'}],imports:[]};
    await evaluate(`new Promise((resolve,reject)=>{const req=indexedDB.open('toeic_mapping_review_v1',1);req.onupgradeneeded=()=>req.result.createObjectStore('workspaces',{keyPath:'key'});req.onerror=()=>reject(req.error);req.onsuccess=()=>{const db=req.result,tx=db.transaction('workspaces','readwrite');tx.objectStore('workspaces').put(${JSON.stringify(preserved)});tx.oncomplete=()=>{db.close();resolve();};tx.onerror=()=>reject(tx.error);};})`);
    for(const route of ['/mapping-review','/ai']){
      await client.send('Page.navigate',{url:origin+route});
      await wait(`location.pathname==='/' && document.querySelector('h1')?.innerText==='Tổng quan hệ thống'`);
      const text=await evaluate('document.body.innerText');
      assert.ok(!/Question–KC|Duyệt Question|Huấn luyện và so sánh/.test(text));
    }
    const actual=await evaluate(`new Promise((resolve,reject)=>{const req=indexedDB.open('toeic_mapping_review_v1',1);req.onerror=()=>reject(req.error);req.onsuccess=()=>{const db=req.result,tx=db.transaction('workspaces','readonly'),q=tx.objectStore('workspaces').get('CLEANUP_TEST_ONLY');q.onsuccess=()=>resolve(q.result);q.onerror=()=>reject(q.error);tx.oncomplete=()=>db.close();};})`);
    assert.deepEqual(actual,preserved);
  });
  await check('all backend calls are intercepted authenticated reads',async()=>{
    const reads=requests.filter(r=>r.method!=='OPTIONS');
    assert.ok(reads.length>=8);assert.ok(reads.every(r=>r.method==='GET'&&r.authorized&&(r.path.startsWith('/api/admin/learning-reports/')||r.path==='/api/admin/dashboard-stats')));
    assert.deepEqual(errors,[]);
  });
  await client.send('Page.navigate',{url:origin+'/learning-assessment'});
  await wait(`document.querySelector('[data-testid="parts-table"] tbody tr[data-row-key="7"]')`);
  await check('mobile layout contains horizontal table scrolling without page overflow',async()=>{
    await client.send('Emulation.setDeviceMetricsOverride',{width:390,height:844,deviceScaleFactor:1,mobile:true});
    await sleep(300);
    assert.ok(await evaluate(`document.documentElement.scrollWidth<=window.innerWidth+1`));
    const mobile=await client.send('Page.captureScreenshot',{format:'png',captureBeyondViewport:true});
    fs.writeFileSync(path.join(output,'report-mobile.png'),Buffer.from(mobile.data,'base64'));
    await selectTab('AI dự đoán');
    await wait(`document.querySelector('[data-testid="ai-predictions"]')`);
    assert.ok(await evaluate(`document.documentElement.scrollWidth<=window.innerWidth+1`));
    const mobileAi=await client.send('Page.captureScreenshot',{format:'png',captureBeyondViewport:true});
    fs.writeFileSync(path.join(output,'report-mobile-ai.png'),Buffer.from(mobileAi.data,'base64'));
    await selectTab('Kết quả đã làm');
    await client.send('Emulation.setDeviceMetricsOverride',{width:1440,height:1100,deviceScaleFactor:1,mobile:false});
  });
  await client.send('Input.dispatchKeyEvent',{type:'keyDown',key:'Escape',code:'Escape',windowsVirtualKeyCode:27});
  await client.send('Input.dispatchKeyEvent',{type:'keyUp',key:'Escape',code:'Escape',windowsVirtualKeyCode:27});
  await sleep(200);
  const shot=await client.send('Page.captureScreenshot',{format:'png',captureBeyondViewport:true});fs.writeFileSync(path.join(output,'report.png'),Buffer.from(shot.data,'base64'));
}catch(e){checks.push({name:'browser_run',passed:false,error:e.message});process.exitCode=1;}
finally{
  fs.writeFileSync(path.join(output,'results.json'),JSON.stringify({checks,requests,errors,db_writes:0,api_intercepted:true},null,2));
  console.log(JSON.stringify({output,checks}));
  if(client){try{await client.send('Browser.close');}catch{}client.close();}else chrome.kill();
  if(chrome.exitCode===null)chrome.kill();
  await new Promise(r=>server.close(r));
}
