// src/modules/questions/questions.model.js
const pool = require("../../../db");

exports.buildWhereClause = (filters) => {
  const { test_id, question_type, part_number, difficulty, search } = filters;

  let conditions = [];
  let params = [];
  let i = 0;

  if (test_id) {
    i++;
    conditions.push(`EXISTS (SELECT 1 FROM test_questions tq WHERE tq.question_id = q.question_id AND tq.test_id = $${i})`);
    params.push(test_id);
  }

  if (question_type) {
    i++;
    conditions.push(`q.question_type = $${i}`);
    params.push(question_type);
  }

  if (part_number) {
    i++;
    conditions.push(`q.part_number = $${i}`);
    params.push(part_number);
  }

  if (difficulty) {
    i++;
    conditions.push(`q.difficulty_level = $${i}`);
    params.push(difficulty);
  }

  if (search) {
    i++;
    if(Number(part_number) === 6) {
      conditions.push(`(q.source_set ILIKE $${i} OR EXISTS (
        SELECT 1 FROM reading_passages rp WHERE rp.passage_id=q.passage_id
        AND (rp.title ILIKE $${i} OR rp.content ILIKE $${i})
      ) OR EXISTS (
        SELECT 1 FROM questions sibling WHERE
        ((q.group_id IS NOT NULL AND sibling.group_id=q.group_id) OR (q.passage_id IS NOT NULL AND sibling.passage_id=q.passage_id))
        AND (sibling.question_text ILIKE $${i} OR sibling.source_question_number::text ILIKE $${i})
      ))`);
    } else conditions.push(`q.question_text ILIKE $${i}`);
    params.push(`%${search}%`);
  }

  if(filters.source_set) {
    if(filters.source_set === '__unassigned__') conditions.push('q.source_set IS NULL');
    else { conditions.push(`lower(q.source_set)=lower($${++i})`); params.push(filters.source_set); }
  }
  const whereClause = conditions.length
    ? `WHERE ${conditions.join(" AND ")}`
    : "";

  return { whereClause, params, paramCount: i };
};

exports.countQuestions = (whereClause, params) =>
  pool.query(`SELECT COUNT(*) FROM questions q ${whereClause}`, params);

const TEST_LINKS_LATERAL = `
      LEFT JOIN LATERAL (
        SELECT
          (array_agg(t.test_id ORDER BY t.test_id))[1] AS test_id,
          string_agg(t.test_name, ', ' ORDER BY t.test_id) AS test_name,
          array_agg(t.test_id ORDER BY t.test_id) AS test_ids,
          (array_agg(tq.order_in_test ORDER BY t.test_id))[1] AS order_in_test,
          jsonb_agg(jsonb_build_object('test_id', t.test_id, 'test_name', t.test_name, 'order_in_test', tq.order_in_test) ORDER BY t.test_id) AS tests
        FROM test_questions tq
        JOIN tests t ON t.test_id = tq.test_id AND t.deleted_at IS NULL
        WHERE tq.question_id = q.question_id
      ) tq_meta ON true
`;

exports.getQuestions = (whereClause, params, limit, offset) =>
  pool.query(
    `
      SELECT q.*, COALESCE((SELECT jsonb_agg(jsonb_build_object('passage_id',p.passage_id,'title',p.title,'content',p.content,'image_url',p.image_url,'translation',to_jsonb(p)->>'translation','explanation',to_jsonb(p)->>'explanation','position',gp.position) ORDER BY gp.position) FROM question_group_passages gp JOIN reading_passages p USING(passage_id) WHERE gp.group_id=q.group_id),'[]'::jsonb) AS passages, 
             tq_meta.test_id,
             tq_meta.test_name,
             COALESCE(tq_meta.test_ids, '{}'::integer[]) AS test_ids,
             COALESCE(tq_meta.tests, '[]'::jsonb) AS tests,
             COALESCE(tq_meta.order_in_test, q.source_question_number) AS order_in_test,
             rp.title as passage_title, rp.content as passage_content, to_jsonb(rp)->>'translation' as passage_translation, to_jsonb(rp)->>'explanation' as passage_explanation, rp.image_url as passage_image_url,
             lm.title as material_title, lm.audio_url as material_audio
      FROM questions q
      ${TEST_LINKS_LATERAL}
      LEFT JOIN reading_passages rp ON q.passage_id = rp.passage_id
      LEFT JOIN listening_materials lm ON q.material_id = lm.material_id
      ${whereClause}
      ORDER BY tq_meta.test_id NULLS LAST, COALESCE(tq_meta.order_in_test, q.source_question_number) NULLS LAST, q.question_id
      LIMIT ${Number(limit)} OFFSET ${Number(offset)}
    `,
    params
  );

exports.getAnswerChoices = (question_id, includeCorrect = false) => {
  let query = `
    SELECT choice_id, choice_text, choice_label
    FROM answer_choices 
    WHERE question_id = $1 
    ORDER BY choice_label
  `;
  if (includeCorrect) {
    query = `
      SELECT choice_id, choice_text, choice_label, is_correct
      FROM answer_choices 
      WHERE question_id = $1 
      ORDER BY choice_label
    `;
  }
  return pool.query(query, [question_id]);
};

exports.getQuestionById = (id) =>
  pool.query(
    `
      SELECT q.*, COALESCE((SELECT jsonb_agg(jsonb_build_object('passage_id',p.passage_id,'title',p.title,'content',p.content,'image_url',p.image_url,'translation',to_jsonb(p)->>'translation','explanation',to_jsonb(p)->>'explanation','position',gp.position) ORDER BY gp.position) FROM question_group_passages gp JOIN reading_passages p USING(passage_id) WHERE gp.group_id=q.group_id),'[]'::jsonb) AS passages, 
             tq_meta.test_id,
             tq_meta.test_name,
             COALESCE(tq_meta.test_ids, '{}'::integer[]) AS test_ids,
             COALESCE(tq_meta.tests, '[]'::jsonb) AS tests,
             COALESCE(tq_meta.order_in_test, q.source_question_number) AS order_in_test,
             rp.title as passage_title, rp.content as passage_content, to_jsonb(rp)->>'translation' as passage_translation, to_jsonb(rp)->>'explanation' as passage_explanation, rp.image_url as passage_image_url,
             lm.title as material_title, lm.audio_url as material_audio,
             lm.transcript as material_transcript
      FROM questions q
      ${TEST_LINKS_LATERAL}
      LEFT JOIN reading_passages rp ON q.passage_id = rp.passage_id
      LEFT JOIN listening_materials lm ON q.material_id = lm.material_id
      WHERE q.question_id = $1
    `,
    [id]
  );


