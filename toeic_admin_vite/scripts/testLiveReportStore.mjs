import test from 'node:test';
import assert from 'node:assert/strict';
import { createLiveReportStore } from '../src/assessmentMvp/liveReportStore.js';
const source={database:'toeic_learning_system',mode:'live_readonly'};
const learners=[{user_id:1,full_name:'A'},{user_id:2,full_name:'B'}];
const report=id=>({source,learner:{user_id:id},parts:Array.from({length:7},(_,i)=>({part:i+1}))});
const settle=()=>new Promise(resolve=>setImmediate(resolve));
function setup(request){
  let state, callback, shown=true, session='admin-a';const timers=new Map(),calls=[];let next=0;
  const store=createLiveReportStore({request:async(p,s)=>{calls.push(p);return request?request(p,s):p==='/learners'?{source,learners}:report(Number(p.split('/').at(-1)));},
    onState:s=>{state=s;},getSession:()=>session,visible:()=>shown,
    subscribe:f=>{callback=f;return()=>{callback=null;};},
    setTimer:(f,ms)=>{timers.set(++next,{f,ms});return next;},clearTimer:id=>timers.delete(id)});
  return {store,calls,timers,get state(){return state;},
    visibility(v){shown=v;callback();},focus(){callback();},session(v){session=v;},
    tick(){const [id,t]=timers.entries().next().value;timers.delete(id);return t.f();}};
}
test('poll every 10 seconds preserves learner selection and reads fresh results',async()=>{
  const s=setup();s.store.start();await settle();assert.equal(s.state.report.learner.user_id,1);
  s.store.select(2);assert.equal(s.state.report,null);await settle();
  assert.equal(s.state.report.learner.user_id,2);
  assert.equal([...s.timers.values()][0].ms,10000);
  await s.tick();assert.equal(s.state.selected,2);assert.equal(s.calls.at(-1),'/learners/2');
  s.store.stop();assert.equal(s.timers.size,0);
});
test('hidden tab stops timers; visibility/focus refresh immediately; unmount cancels',async()=>{
  const s=setup();s.store.start();await settle();s.visibility(false);assert.equal(s.timers.size,0);
  const n=s.calls.length;s.visibility(true);await settle();assert.equal(s.calls.length,n+2);
  s.focus();await settle();assert.equal(s.calls.length,n+4);s.store.stop();assert.equal(s.timers.size,0);
});
test('manual refresh retries failed API without showing previous report as current',async()=>{
  let fail=false;const s=setup(p=>{if(fail)throw Error('API unavailable');return p==='/learners'?{source,learners}:report(1);});
  s.store.start();await settle();fail=true;await s.store.reload();
  assert.equal(s.state.report,null);assert.match(s.state.error,/unavailable/);
  fail=false;await s.store.reload();assert.equal(s.state.error,'');assert.equal(s.state.report.learner.user_id,1);s.store.stop();
});
test('late response for previous learner cannot overwrite current learner',async()=>{
  let delayed, pending=false;
  const s=setup(p=>p==='/learners'?{source,learners}:p==='/learners/1'&&pending?new Promise(r=>{delayed=r;}):report(Number(p.split('/').at(-1))));
  s.store.start();await settle();pending=true;const old=s.store.reload();await settle();
  s.store.select(2);await settle();assert.equal(s.state.report.learner.user_id,2);
  delayed(report(1));await old;assert.equal(s.state.report.learner.user_id,2);s.store.stop();
});
test('reject wrong DB, mismatched learner or incomplete Parts',async()=>{
  for(const bad of [{...report(1),source:{...source,database:'source'}},report(2),{...report(1),parts:[]}]){
    const s=setup(p=>p==='/learners'?{source,learners}:bad);s.store.start();await settle();
    assert.equal(s.state.report,null);assert.ok(s.state.error);s.store.stop();
  }
});
test('empty learner list is distinct from API error',async()=>{
  const s=setup(()=>({source,learners:[]}));s.store.start();await settle();
  assert.equal(s.state.selected,null);assert.equal(s.state.report,null);assert.equal(s.state.error,'');assert.equal(s.state.busy,false);s.store.stop();
});
test('changed admin session discards outstanding response and resets selection',async()=>{
  let finish;const s=setup(p=>p==='/learners'?{source,learners}:new Promise(r=>{finish=r;}));
  s.store.start();await settle();s.session('admin-b');finish(report(1));await settle();
  assert.equal(s.state.report,null);assert.equal(s.state.selected,null);assert.deepEqual(s.state.learners,[]);
  assert.match(s.state.error,/đăng nhập/);s.store.stop();
});
