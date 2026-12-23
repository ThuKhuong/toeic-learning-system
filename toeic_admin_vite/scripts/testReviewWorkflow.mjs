import {test} from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import {createRequire} from 'node:module';
import {makeDecision,validateBundle,workspaceKey,mergeHistory,sortedQueue,mediaUrl} from './legacy/mapping-review/reviewWorkflow.js';
const require=createRequire(import.meta.url);
const oldCore=require('../../toeic-ai/reports/mapping_review_v1/review_core.js');
const data=JSON.parse(fs.readFileSync(new URL('./legacy/mapping-review/questionKcReview.json',import.meta.url),'utf8'));
const actor={user_id:999999,full_name:'TEST ONLY',role:'ADMIN'};
const mapping=data.mappings.find(m=>m.question_id===48);
const form={status:'approved',kc:'r_vocabulary_context',role:'primary',reason:'In-memory test only',inspected:true};
const bundle=events=>({format_version:1,source_bundle_sha256:data.source_bundle_sha256,events});
test('Frozen package has 69 original Pending edges / 66 questions / zero decisions',()=>{
  assert.equal(data.mappings.length,69);assert.equal(data.questions.length,66);assert.ok(data.mappings.every(m=>m.status==='pending_review'));assert.deepEqual(validateBundle(bundle([]),data),{});
});
test('Priority queue starts with exact requested nine question IDs including secondary edges',()=>{
  const q=sortedQueue(data,{}, {priorityOnly:true});assert.deepEqual([...new Set(q.map(m=>m.question_id))],data.priority_question_ids);assert.equal(q.length,11);
});
test('One approval changes only one edge and exports to existing ReviewCore',()=>{
  const event=makeDecision(data,mapping.mapping_id,form,actor,[]);
  const state=oldCore.validateBundle(bundle([event]),data);assert.equal(Object.keys(state).length,1);assert.equal(event.assessment_eligible,false);assert.equal(event.reviewer_user_id,actor.user_id);
});
test('Edit, reject, return Pending append revisions without deleting history',()=>{
  const e1=makeDecision(data,mapping.mapping_id,form,actor,[]);
  const e2=makeDecision(data,mapping.mapping_id,{...form,status:'rejected'},actor,[e1]);
  const e3=makeDecision(data,mapping.mapping_id,{...form,status:'pending_review'},actor,[e1,e2]);
  assert.equal(e3.review_revision,3);assert.equal(validateBundle(bundle([e1,e2,e3]),data)[mapping.mapping_id].review_status,'pending_review');
});
test('Missing reason, inspection or ADMIN prevents approval',()=>{
  for(const values of [{...form,reason:' '},{...form,inspected:false}])assert.throws(()=>makeDecision(data,mapping.mapping_id,values,actor,[]));
  assert.throws(()=>makeDecision(data,mapping.mapping_id,form,{...actor,role:'STUDENT'},[]));
});
test('KC must belong to correct Part and section',()=>{
  assert.throws(()=>makeDecision(data,mapping.mapping_id,{...form,kc:'l_detail'},actor,[]));
});
test('Two primary approvals for same question are blocked',()=>{
  const m=data.mappings.find(m=>m.question_id===42&&m.kc_role==='primary');
  const s=data.mappings.find(m=>m.question_id===42&&m.kc_role==='secondary');
  const e=makeDecision(data,m.mapping_id,{...form,kc:m.knowledge_component},actor,[]);
  assert.throws(()=>makeDecision(data,s.mapping_id,{...form,kc:s.knowledge_component},actor,[e]));
});
test('Duplicate KC across primary/secondary is blocked',()=>{
  const m=data.mappings.find(m=>m.question_id===42&&m.kc_role==='primary');
  const s=data.mappings.find(m=>m.question_id===42&&m.kc_role==='secondary');
  const e=makeDecision(data,m.mapping_id,{...form,kc:m.knowledge_component},actor,[]);
  assert.throws(()=>makeDecision(data,s.mapping_id,{...form,kc:m.knowledge_component,role:'secondary'},actor,[e]));
});
test('Wrong source hash, future date, missing/duplicate revision cannot import',()=>{
  const e=makeDecision(data,mapping.mapping_id,form,actor,[]);
  assert.throws(()=>validateBundle({...bundle([e]),source_bundle_sha256:'wrong'},data));
  assert.throws(()=>validateBundle(bundle([{...e,reviewed_at_utc:'2099-01-01T00:00:00.000Z'}]),data));
  assert.throws(()=>validateBundle(bundle([e,e]),data));
});
test('Import keeps compatible history and refuses forks',()=>{
  const e=makeDecision(data,mapping.mapping_id,form,actor,[]);
  const later=makeDecision(data,mapping.mapping_id,{...form,status:'rejected'},actor,[e]);
  assert.equal(mergeHistory([e],[e,later]).length,2);assert.equal(mergeHistory([e,later],[e]).length,2);
  assert.throws(()=>mergeHistory([e],[{...e,review_notes:'fork'}]));
});
test('Workspaces isolate source, API environment and admin identity',()=>{
  assert.notEqual(workspaceKey(data,'http://localhost:3001/api',1),workspaceKey(data,'http://localhost:3001/api',2));
  assert.notEqual(workspaceKey(data,'http://localhost:3001/api',1),workspaceKey(data,'http://localhost:3000/api',1));
});
test('Media stays on configured backend /uploads only',()=>{
  assert.equal(mediaUrl('/uploads/a.mp3','http://localhost:3001/api'),'http://localhost:3001/uploads/a.mp3');
  for(const url of ['https://other/a.mp3','/uploads/../secret','/uploads/%2e%2e/secret','/uploads/a?token=x'])assert.equal(mediaUrl(url,'http://localhost:3001/api'),'');
});
test('Pending filter does not silently approve 60 favorable Codex analyses',()=>{
  assert.equal(sortedQueue(data,{}, {status:'pending_review'}).length,69);
  assert.equal(Object.keys(validateBundle(bundle([]),data)).length,0);
});
