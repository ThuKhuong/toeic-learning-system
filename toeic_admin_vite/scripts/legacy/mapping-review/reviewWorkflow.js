// Pure validation compatible with Mapping Dry-run format_version=1.
export function validateBundle(bundle, data) {
  if (bundle?.format_version !== 1 || bundle.source_bundle_sha256 !== data.source_bundle_sha256 || !Array.isArray(bundle.events)) throw Error('Hồ sơ không khớp nguồn taxonomy.');
  const current = {};
  for (const event of bundle.events) {
    const m = data.mappings.find(row => row.mapping_id === event.mapping_id);
    if (!m || event.question_id !== m.question_id || event.taxonomy_version !== m.taxonomy_version || event.question_content_sha256 !== m.question_content_sha256) throw Error('Mapping, câu hỏi hoặc phiên bản không khớp.');
    if (!['approved', 'rejected', 'pending_review'].includes(event.review_status) || event.assessment_eligible !== false) throw Error('Trạng thái quyết định không hợp lệ.');
    if (!event.reviewer?.trim() || !event.review_notes?.trim()) throw Error('Cần người duyệt và lý do.');
    const date = event.reviewed_at_utc;
    if (typeof date !== 'string' || !/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z$/.test(date) || !Number.isFinite(Date.parse(date)) || new Date(date).toISOString() !== date || Date.parse(date) > Date.now() + 30000) throw Error('Thời gian duyệt không hợp lệ.');
    if (event.review_revision !== (current[m.mapping_id]?.review_revision || 0) + 1) throw Error('Revision bị thiếu hoặc trùng.');
    const kc = data.components.find(k => k.kc_code === event.reviewed_knowledge_component);
    if (event.reviewed_knowledge_component && (!kc || kc.section !== m.section || !kc.applicable_parts.split(';').includes(String(m.part_number)))) throw Error('KC không thuộc Part/Section này.');
    if (event.review_status === 'approved') {
      if (!kc || !['primary', 'secondary'].includes(event.reviewed_kc_role) || event.content_inspected !== true || m.evidence_status === 'insufficient_evidence') throw Error('Cần kiểm tra đủ nội dung, KC và vai trò trước khi duyệt.');
      for (const other of Object.values(current)) {
        if (other.mapping_id === m.mapping_id || other.question_id !== m.question_id || other.review_status !== 'approved') continue;
        if (other.reviewed_knowledge_component === kc.kc_code) throw Error('Câu đã có KC được duyệt này.');
        if (other.reviewed_kc_role === 'primary' && event.reviewed_kc_role === 'primary') throw Error('Mỗi câu chỉ có một primary được duyệt.');
      }
    }
    current[m.mapping_id] = event;
  }
  return current;
}

export function workspaceKey(data, apiUrl, userId) {
  return JSON.stringify([data.source_bundle_sha256, apiUrl.replace(/\/$/, ''), Number(userId)]);
}

export function mergeHistory(existing, incoming) {
  const min = Math.min(existing.length, incoming.length);
  for (let i = 0; i < min; i++) if (JSON.stringify(existing[i]) !== JSON.stringify(incoming[i])) throw Error('Hồ sơ phân nhánh với lịch sử hiện tại; không ghi đè. Hãy giữ cả hai JSON để đối chiếu.');
  return incoming.length > existing.length ? incoming : existing;
}

export function makeDecision(data, mappingId, form, actor, events, now = new Date().toISOString()) {
  const current = validateBundle({format_version:1,source_bundle_sha256:data.source_bundle_sha256,events}, data);
  const m = data.mappings.find(row => row.mapping_id === mappingId);
  if (!m || actor?.role !== 'ADMIN' || !Number.isInteger(actor.user_id) || actor.user_id < 1 || actor.is_active === false) throw Error('Cần tài khoản quản trị hợp lệ.');
  const event = {mapping_id:m.mapping_id,question_id:m.question_id,taxonomy_version:m.taxonomy_version,
    question_content_sha256:m.question_content_sha256,review_status:form.status,
    reviewed_knowledge_component:form.kc,reviewed_kc_role:form.role,review_notes:form.reason.trim(),
    content_inspected:form.inspected === true,reviewer:`${actor.full_name || actor.email || 'Admin'} (user_id=${actor.user_id})`,
    reviewer_user_id:actor.user_id,reviewed_at_utc:now,review_revision:(current[mappingId]?.review_revision||0)+1,assessment_eligible:false};
  validateBundle({format_version:1,source_bundle_sha256:data.source_bundle_sha256,events:[...events,event]}, data);
  return event;
}

export function sortedQueue(data, current, {query = '', status = '', priorityOnly = false} = {}) {
  const priority = data.priority_question_ids;
  return data.mappings.filter(m => (!priorityOnly || priority.includes(m.question_id)) && (!status || (current[m.mapping_id]?.review_status || 'pending_review') === status) &&
    `${m.question_id} ${m.knowledge_component} ${current[m.mapping_id]?.reviewed_knowledge_component || ''} ${m.part_number}`.toLowerCase().includes(query.toLowerCase().trim()))
    .sort((a,b) => {
      const rank = q => priority.includes(q) ? priority.indexOf(q) : priority.length;
      return rank(a.question_id)-rank(b.question_id)||Number(a.part_number)-Number(b.part_number)||a.question_id-b.question_id||(a.kc_role==='primary'?-1:1);
    });
}

export function mediaUrl(raw, apiUrl) {
  if (!raw || !raw.startsWith('/uploads/')) return '';
  let decoded;
  try { decoded=decodeURIComponent(raw); } catch { return ''; }
  if(decoded.includes('..') || /[\\?#]/.test(decoded))return '';
  return new URL(raw, apiUrl).href;
}
