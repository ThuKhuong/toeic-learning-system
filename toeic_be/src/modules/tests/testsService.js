const { assertTestsEditable, assertQuestionsEditable, withContentTransaction } = require('./contentGuard');
const TestsModel = require("./testsModel");
const pool = require("../../../db");
const {assertUniqueTestName} = require('./testNameGuard');
const { startAttempt, submitAnswer, finishAttempt, getAttemptResults } = require("./attemptService");

// Called only by the authenticated admin route; student access still requires ownership.
async function adminGetAttemptResults(attemptId) {
  const summary = await TestsModel.getAttemptSummary(attemptId);
  if (!summary) throw Object.assign(new Error('Attempt not found'), { status: 404 });
  const result = await getAttemptResults(attemptId, summary.user_id);
  return { ...result, attempt: { ...summary, ...result.attempt } };
}

// STUDENT SERVICES

async function listTests(part = null) {
  return await TestsModel.getAllTests(part);
}

async function getFullTestForStudent(test_id, includeAnswers = false) {
  const test = await TestsModel.getTestById(test_id);
  if (!test) return null;

  const questions = await TestsModel.getTestQuestions(test_id);

  const formatted = await Promise.all(
    questions.map(async (q) => {
      const choices = await TestsModel.getQuestionChoices(
        q.question_id,
        includeAnswers
      );

      // LƯU Ý: Luôn xóa correct_answer và explanation khi đang làm bài
      // Chỉ trả về correct_answer khi xem kết quả (trong getAttemptResults)
      // includeAnswers chỉ ảnh hưởng đến việc trả về is_correct trong choices
      const questionData = {
        ...q,
        choices,
      };

      // Chỉ ẩn đáp án khi không yêu cầu kèm đáp án
      if (!includeAnswers) {
        delete questionData.correct_answer;
        delete questionData.explanation;
        delete questionData.material_transcript;
        delete questionData.passage_translation;
        delete questionData.passage_explanation;
        questionData.passages = (questionData.passages || []).map(({translation, explanation, ...passage}) => passage);
      }

      return questionData;
    })
  );

  return { ...test, questions: formatted };
}

async function getUserAttempts(user_id) {
  return await TestsModel.getUserAttempts(user_id);
}

// ADMIN SERVICES

async function adminListTests(query) {
  return await TestsModel.getAllTests(null, { includeDrafts: true });
}

async function adminGetTestDetails(id) {
  const test = await TestsModel.getTestById(id, { includeDrafts: true });
  if (!test) return null;

  const questions = await TestsModel.getTestQuestions(id);

  const withChoices = await Promise.all(
    questions.map(async (q) => {
      return {
        ...q,
        choices: await TestsModel.getQuestionChoices(q.question_id, true),
      };
    })
  );

  return { ...test, questions: withChoices };
}

async function adminCreateTest(data) {
  return withContentTransaction(async client => {
    const test_name = await assertUniqueTestName(client, data.test_name);
    return TestsModel.createTest({...data, test_name}, client);
  });
}

// ============================================================================
// TẠO ĐỀ THI & QUẢN LÝ ĐỀ THI (FULL / MINI / PART TEST)
// - adminCreateTestWithQuestions: tạo đề mới + tự động gán câu hỏi theo Part/bộ đề
//   (hỗ trợ tùy chọn reuse_assigned: dùng lại câu đã thuộc đề khác hay không).
// - adminGetUnassignedQuestions: lấy danh sách câu hỏi cho modal chọn thủ công,
//   kèm danh sách assigned_tests để Admin thấy câu đó đang thuộc những đề nào.
// ============================================================================
async function adminCreateTestWithQuestions(data) {
  const client = await pool.connect();
  try {
    await client.query("BEGIN");
    data = {...data, test_name: await assertUniqueTestName(client, data.test_name)};
    const {
      test_name,
      test_type,
      description,
      time_limit,
      difficulty_level,
      parts,
      total_questions,
      part_number,
      created_by,
      reuse_assigned,
      is_active,
      publication_status,
    } = data;

    // Bước 1: Tạo bản ghi đề thi mới trong bảng tests
    const newTest = await TestsModel.createTest({
      test_name,
      test_type,
      description,
      time_limit,
      difficulty_level,
      parts,
      created_by,
      is_active,
      publication_status,
    }, client);

    const count = Number(total_questions);
    if(!Number.isInteger(count) || count<1 || count>200) throw Object.assign(new Error('Số câu phải từ 1 đến 200.'),{status:400});
    const pn = Number(part_number) || 5;

    // Bước 2: Chọn danh sách câu hỏi (tự động hoặc theo question_ids thủ công) rồi gán vào bảng test_questions
    let selectedIds = [];
    if (count > 0) {
      selectedIds = await require('./questionSelection').selectQuestions(client, {
        part_number: pn, total_questions: count, source_set: data.source_set, selection_mode: data.selection_mode, question_ids: data.question_ids, reuse_assigned,
      });

      for (let i = 0; i < selectedIds.length; i++) {
        await client.query(
          `INSERT INTO test_questions (test_id, question_id, order_in_test)
           VALUES ($1, $2, $3)
           ON CONFLICT (test_id, question_id) DO NOTHING`,
          [newTest.test_id, selectedIds[i], i + 1]
        );
      }
    }

    // Bước 3: Đếm lại tổng số câu hỏi thực tế đã gán và cập nhật vào bảng tests
    const totalRes = await client.query(
      `SELECT COUNT(*)::int AS total FROM test_questions WHERE test_id=$1`,
      [newTest.test_id]
    );
    const total = totalRes.rows[0].total;
    await client.query(`UPDATE tests SET total_questions=$1 WHERE test_id=$2`, [
      total,
      newTest.test_id,
    ]);

    await client.query("COMMIT");

    const questions = await TestsModel.getTestQuestions(newTest.test_id);
    const assigned = selectedIds.length;
    return {
      test: { ...newTest, total_questions: total },
      assigned,
      questions,
      warning: null,
    };
  } catch (e) {
    await client.query("ROLLBACK");
    throw e;
  } finally {
    client.release();
  }
}

// Tự động chọn và bổ sung thêm câu hỏi theo Part/bộ đề vào một đề thi đã tồn tại
async function adminAutoGenerateQuestions(data) {
  const client = await pool.connect();
  try {
    await client.query("BEGIN");
    const { test_id, part_number, total_questions, reuse_assigned } = data;
    const test = await TestsModel.getTestById(Number(test_id), { includeDrafts: true });
    if (!test) throw Object.assign(new Error("TEST_NOT_FOUND"), { status: 404 });
    await assertTestsEditable(client, [test.test_id]);

    const pn = Number(part_number) || 5;
    const count = Number(total_questions);
    if(!Number.isInteger(count) || count<1 || count>200) throw Object.assign(new Error('Số câu phải từ 1 đến 200.'),{status:400});

    const maxOrderRes = await client.query(
      `SELECT COALESCE(MAX(order_in_test),0) AS max_order FROM test_questions WHERE test_id=$1`,
      [test.test_id]
    );
    let startOrder = Number(maxOrderRes.rows[0].max_order) || 0;

    let selectedIds = [];
    if (count > 0) {
      selectedIds = await require('./questionSelection').selectQuestions(client, {
        part_number: pn, total_questions: count, source_set: data.source_set, selection_mode: data.selection_mode, question_ids: data.question_ids, reuse_assigned, exclude_test_id: test.test_id,
      });

      for (let i = 0; i < selectedIds.length; i++) {
        await client.query(
          `INSERT INTO test_questions (test_id, question_id, order_in_test)
           VALUES ($1, $2, $3)
           ON CONFLICT (test_id, question_id) DO NOTHING`,
          [test.test_id, selectedIds[i], startOrder + i + 1]
        );
      }
    }

    const totalRes = await client.query(
      `SELECT COUNT(*)::int AS total FROM test_questions WHERE test_id=$1`,
      [test.test_id]
    );
    const total = totalRes.rows[0].total;

    await client.query(`UPDATE tests SET total_questions=$1 WHERE test_id=$2`, [
      total,
      test.test_id,
    ]);

    await client.query("COMMIT");

    const questions = await TestsModel.getTestQuestions(test.test_id);
    return {
      test: { ...test, total_questions: total },
      assigned: selectedIds.length,
      questions,
      warning:
        selectedIds.length === 0 && count > 0
          ? pn === 1
            ? "Không tìm thấy material_id nào có đủ 6 câu hỏi Part 1. Vui lòng kiểm tra lại dữ liệu."
            : pn === 2
            ? "Không tìm thấy material_id nào có đủ 25 câu hỏi Part 2. Vui lòng kiểm tra lại dữ liệu."
            : `Không tìm thấy đủ ${count} câu hỏi Part ${pn}. Vui lòng kiểm tra lại dữ liệu.`
          : null,
    };
  } catch (e) {
    await client.query("ROLLBACK");
    throw e;
  } finally {
    client.release();
  }
}

async function adminUpdateTest(id, data) {
  if (!await TestsModel.getTestById(id, { includeDrafts: true })) return null;
  if (Object.keys(data).length === 1 && data.publication_status !== undefined) {
    if (!['draft','published','unpublished'].includes(data.publication_status)) throw Object.assign(new Error('Trạng thái không hợp lệ'),{status:400});
    const result=await pool.query('UPDATE tests SET publication_status=$2, updated_at=CURRENT_TIMESTAMP WHERE test_id=$1 AND deleted_at IS NULL RETURNING *',[id,data.publication_status]);
    return result.rows[0];
  }
  return withContentTransaction(async client => {
    if (data.test_name !== undefined) data = {...data, test_name: await assertUniqueTestName(client, data.test_name, id)};
    await assertTestsEditable(client, [id]);
    return TestsModel.updateTest(id, data, client);
  });
}

async function adminDeleteTest(id) {
  // Preserve the test, its questions and all attempts for history and review.
  return TestsModel.softDeleteTest(id);
}

async function adminGetStatistics(id) {
  return await TestsModel.getTestStatistics(id);
}

const FULL_TEST_PART_COUNTS = {
  1: 6,
  2: 25,
  3: 39,
  4: 30,
  5: 30,
  6: 16,
  7: 54,
};

async function adminGetFullTestAvailability({ source_set, reuse_assigned = false, exclude_test_id = null } = {}) {
  const { eligibility } = require('./questionSelection');
  const parts = [];
  for (let pn = 1; pn <= 7; pn++) {
    const required = FULL_TEST_PART_COUNTS[pn];
    const { where, params } = eligibility({ part_number: pn, source_set, reuse_assigned, exclude_test_id });
    const result = await pool.query(`SELECT COUNT(*)::int AS available FROM questions q WHERE ${where}`, params);
    const available = result.rows[0]?.available || 0;
    parts.push({ part_number: pn, required, available, enough: available >= required });
  }
  const total_required = 200;
  const total_available = parts.reduce((sum, p) => sum + Math.min(p.available, p.required), 0);
  const ready = parts.every(p => p.enough);

  // Kiểm tra xem bộ đề nguồn này đã từng được dùng để tạo Full Test / Mini Test nào chưa (chỉ xét đề chưa xóa)
  let existing_full_tests = [];
  let existing_mini_tests = [];
  if (source_set && source_set !== '__unassigned__' && String(source_set).trim()) {
    const existingRes = await pool.query(
      `SELECT t.test_id, t.test_name, t.test_type, t.publication_status, t.total_questions,
              COUNT(DISTINCT tq.question_id)::int AS matched_questions
       FROM tests t
       JOIN test_questions tq ON tq.test_id = t.test_id
       JOIN questions q ON q.question_id = tq.question_id
       WHERE t.deleted_at IS NULL
         AND t.test_type IN ('full_test', 'mini_test')
         AND lower(q.source_set) = lower($1)
       GROUP BY t.test_id, t.test_name, t.test_type, t.publication_status, t.total_questions
       ORDER BY t.created_at DESC`,
      [String(source_set).trim()]
    );
    existing_full_tests = existingRes.rows.filter(r => r.test_type === 'full_test');
    existing_mini_tests = existingRes.rows.filter(r => r.test_type === 'mini_test');
  }

  return {
    source_set: source_set || null,
    total_required,
    total_available,
    ready,
    parts,
    existing_full_tests,
    existing_mini_tests,
  };
}

// Tạo 1 đề Full Test chuẩn 200 câu (Part 1–7) từ 1 bộ đề nguồn trong 1 transaction duy nhất
async function adminCreateFullTest(data) {
  const client = await pool.connect();
  try {
    await client.query("BEGIN");
    const test_name = await assertUniqueTestName(client, data.test_name);
    const {
      description,
      time_limit = 120,
      difficulty_level,
      source_set,
      reuse_assigned = false,
      is_active,
      publication_status,
      created_by,
      selection_mode = 'ordered',
    } = data;

    if (!source_set || !String(source_set).trim()) {
      throw Object.assign(new Error('Vui lòng chọn Bộ đề nguồn để tạo Full Test 200 câu.'), { status: 400 });
    }

    const newTest = await TestsModel.createTest({
      test_name,
      test_type: 'full_test',
      description,
      time_limit: Number(time_limit) || 120,
      difficulty_level,
      parts: [1, 2, 3, 4, 5, 6, 7],
      created_by,
      is_active,
      publication_status,
    }, client);

    const { selectQuestions } = require('./questionSelection');
    const allSelectedIds = [];
    const parts_summary = [];

    for (let pn = 1; pn <= 7; pn++) {
      const required = FULL_TEST_PART_COUNTS[pn];
      let partIds;
      try {
        partIds = await selectQuestions(client, {
          part_number: pn,
          total_questions: required,
          source_set,
          selection_mode,
          reuse_assigned,
        });
      } catch (err) {
        throw Object.assign(
          new Error(`Part ${pn} không đủ ${required} câu phù hợp trong bộ đề "${source_set}". ${err.message || ''}`.trim()),
          { status: err.status || 400 }
        );
      }
      parts_summary.push({ part_number: pn, assigned: partIds.length, required });
      allSelectedIds.push(...partIds);
    }

    for (let i = 0; i < allSelectedIds.length; i++) {
      await client.query(
        `INSERT INTO test_questions (test_id, question_id, order_in_test)
         VALUES ($1, $2, $3)
         ON CONFLICT (test_id, question_id) DO NOTHING`,
        [newTest.test_id, allSelectedIds[i], i + 1]
      );
    }

    const totalRes = await client.query(
      `SELECT COUNT(*)::int AS total FROM test_questions WHERE test_id=$1`,
      [newTest.test_id]
    );
    const total = totalRes.rows[0].total;
    await client.query(`UPDATE tests SET total_questions=$1 WHERE test_id=$2`, [total, newTest.test_id]);

    await client.query("COMMIT");

    return {
      test: { ...newTest, total_questions: total },
      assigned: total,
      parts_summary,
      warning: null,
    };
  } catch (e) {
    await client.query("ROLLBACK");
    throw e;
  } finally {
    client.release();
  }
}

// Tạo nhanh 1 đề Mini Test gồm nhiều Part với số câu tùy chỉnh từng Part trong 1 transaction duy nhất
async function adminCreateMiniTest(data) {
  const client = await pool.connect();
  try {
    await client.query("BEGIN");
    const test_name = await assertUniqueTestName(client, data.test_name);
    const {
      description,
      time_limit = 35,
      difficulty_level,
      source_set,
      reuse_assigned = false,
      is_active,
      publication_status,
      created_by,
      selection_mode = 'ordered',
      part_counts,
    } = data;

    const entries = [];
    if (part_counts && typeof part_counts === 'object' && !Array.isArray(part_counts)) {
      for (let pn = 1; pn <= 7; pn++) {
        const c = Number(part_counts[pn] ?? part_counts[String(pn)] ?? 0);
        if (c > 0) {
          if (!Number.isInteger(c)) throw Object.assign(new Error(`Số câu của Part ${pn} phải là số nguyên dương.`), { status: 400 });
          entries.push({ part_number: pn, count: c });
        }
      }
    } else if (Array.isArray(part_counts)) {
      for (const item of part_counts) {
        const pn = Number(item?.part_number);
        const c = Number(item?.count || 0);
        if (c > 0) {
          if (!Number.isInteger(pn) || pn < 1 || pn > 7 || !Number.isInteger(c)) {
            throw Object.assign(new Error('Cấu hình số câu theo Part không hợp lệ.'), { status: 400 });
          }
          entries.push({ part_number: pn, count: c });
        }
      }
      entries.sort((a, b) => a.part_number - b.part_number);
    }

    if (!entries.length) {
      throw Object.assign(new Error('Vui lòng nhập số câu (> 0) cho ít nhất 1 Part.'), { status: 400 });
    }
    const requestedTotal = entries.reduce((sum, e) => sum + e.count, 0);
    if (requestedTotal < 1 || requestedTotal > 200) {
      throw Object.assign(new Error('Tổng số câu Mini Test phải từ 1 đến 200.'), { status: 400 });
    }

    const includedParts = entries.map(e => e.part_number);
    const newTest = await TestsModel.createTest({
      test_name,
      test_type: 'mini_test',
      description,
      time_limit: Number(time_limit) || 35,
      difficulty_level,
      parts: includedParts,
      created_by,
      is_active,
      publication_status,
    }, client);

    const { selectQuestions } = require('./questionSelection');
    const allSelectedIds = [];
    const parts_summary = [];

    for (const { part_number: pn, count } of entries) {
      let partIds;
      try {
        partIds = await selectQuestions(client, {
          part_number: pn,
          total_questions: count,
          source_set,
          selection_mode,
          reuse_assigned,
        });
      } catch (err) {
        const hint = [3, 4].includes(pn)
          ? ' (Lưu ý: Part 3/4 mỗi nhóm 3 câu nên cần nhập bội số của 3.)'
          : pn === 6
          ? ' (Lưu ý: Part 6 mỗi đoạn 4 câu nên cần nhập bội số của 4.)'
          : '';
        throw Object.assign(
          new Error(`Part ${pn} không lấy được ${count} câu phù hợp.${hint} ${err.message || ''}`.trim()),
          { status: err.status || 400 }
        );
      }
      parts_summary.push({ part_number: pn, assigned: partIds.length, required: count });
      allSelectedIds.push(...partIds);
    }

    for (let i = 0; i < allSelectedIds.length; i++) {
      await client.query(
        `INSERT INTO test_questions (test_id, question_id, order_in_test)
         VALUES ($1, $2, $3)
         ON CONFLICT (test_id, question_id) DO NOTHING`,
        [newTest.test_id, allSelectedIds[i], i + 1]
      );
    }

    const totalRes = await client.query(
      `SELECT COUNT(*)::int AS total FROM test_questions WHERE test_id=$1`,
      [newTest.test_id]
    );
    const total = totalRes.rows[0].total;
    await client.query(`UPDATE tests SET total_questions=$1 WHERE test_id=$2`, [total, newTest.test_id]);

    await client.query("COMMIT");

    return {
      test: { ...newTest, total_questions: total },
      assigned: total,
      parts_summary,
      warning: null,
    };
  } catch (e) {
    await client.query("ROLLBACK");
    throw e;
  } finally {
    client.release();
  }
}

async function adminGetAvailability(options) {
  const {where,params} = require('./questionSelection').eligibility(options);
  const result = await pool.query(`SELECT COUNT(*)::int AS available FROM questions q WHERE ${where}`,params);
  let existing_part_tests = [];
  let existing_mini_tests = [];
  let existing_full_tests = [];
  const sourceSet = options?.source_set;
  const pn = Number(options?.part_number);
  const excludeId = options?.exclude_test_id != null && Number.isInteger(Number(options.exclude_test_id)) ? Number(options.exclude_test_id) : null;
  if (sourceSet && sourceSet !== '__unassigned__' && String(sourceSet).trim()) {
    const qParams = [String(sourceSet).trim()];
    let excludeClause = '';
    if (excludeId != null) {
      qParams.push(excludeId);
      excludeClause = ` AND t.test_id <> $${qParams.length}`;
    }
    const existingRes = await pool.query(
      `SELECT t.test_id, t.test_name, t.test_type, t.publication_status, t.total_questions,
              BOOL_OR(q.part_number = ${Number.isInteger(pn) ? pn : -1}) AS has_target_part,
              COUNT(DISTINCT tq.question_id)::int AS matched_questions
       FROM tests t
       JOIN test_questions tq ON tq.test_id = t.test_id
       JOIN questions q ON q.question_id = tq.question_id
       WHERE t.deleted_at IS NULL
         AND lower(q.source_set) = lower($1)${excludeClause}
       GROUP BY t.test_id, t.test_name, t.test_type, t.publication_status, t.total_questions
       ORDER BY t.created_at DESC`,
      qParams
    );
    existing_part_tests = existingRes.rows.filter(r => r.test_type === 'part_test' && r.has_target_part);
    existing_mini_tests = existingRes.rows.filter(r => r.test_type === 'mini_test');
    existing_full_tests = existingRes.rows.filter(r => r.test_type === 'full_test');
  }
  return {
    available: result.rows[0]?.available || 0,
    existing_part_tests,
    existing_mini_tests,
    existing_full_tests,
  };
}

// Lấy danh sách câu hỏi chưa gán theo part và difficulty
async function adminGetUnassignedQuestions({
  source_set,
  part_number,
  difficulty_level,
  reuse_assigned = false,
  exclude_test_id = null,
  page = 1,
  limit = 50,
}) {
  try {
    const pn = Number(part_number);
    const offset = (Number(page) - 1) * Number(limit);

    if (!pn || isNaN(pn)) {
      return {
        questions: [],
        total: 0,
        page: Number(page),
        limit: Number(limit),
        totalPages: 0,
      };
    }

    const {where, params} = require('./questionSelection').eligibility({part_number:pn,source_set,reuse_assigned,exclude_test_id});
    const whereClause = `WHERE ${where}`;

    // Query để lấy câu hỏi với choices
    const sql = `
      SELECT 
        q.question_id,
        q.question_text,
        q.source_set, q.source_question_number,
        q.part_number,
        q.difficulty_level,
        q.correct_answer,
        q.material_id,
        q.passage_id,
        json_agg(
          json_build_object(
            'choice_id', ac.choice_id,
            'choice_label', ac.choice_label,
            'choice_text', ac.choice_text
          ) ORDER BY ac.choice_label
        ) FILTER (WHERE ac.choice_id IS NOT NULL) as choices,
        COALESCE((
          SELECT json_agg(
            json_build_object(
              'test_id', t.test_id,
              'test_name', t.test_name,
              'test_type', t.test_type
            ) ORDER BY
              CASE t.test_type WHEN 'full_test' THEN 1 WHEN 'mini_test' THEN 2 ELSE 3 END,
              t.test_name
          )
          FROM test_questions tq
          JOIN tests t ON t.test_id = tq.test_id
          WHERE tq.question_id = q.question_id AND t.deleted_at IS NULL
        ), '[]'::json) AS assigned_tests
      FROM questions q
      LEFT JOIN answer_choices ac ON q.question_id = ac.question_id
      ${whereClause}
      GROUP BY q.question_id
      ORDER BY q.source_set NULLS LAST, q.source_question_number NULLS LAST, q.question_id
      LIMIT $${params.length + 1} OFFSET $${params.length + 2}
    `;

    const countSql = `
      SELECT COUNT(*)::int AS total
      FROM questions q
      ${whereClause}
    `;

    const [result, countResult] = await Promise.all([
      pool.query(sql, [...params, Number(limit), offset]),
      pool.query(countSql, params),
    ]);

    return {
      questions: result.rows,
      total: countResult.rows[0]?.total ?? 0,
      page: Number(page),
      limit: Number(limit),
      totalPages: Math.ceil((countResult.rows[0]?.total ?? 0) / Number(limit)),
    };
  } catch (error) {
    console.error("Error in adminGetUnassignedQuestions:", error);
    throw error;
  }
}

// Gán câu hỏi vào test (manual assignment)
async function adminAssignQuestionsToTest({ test_id, question_ids }) {
  const client = await pool.connect();
  try {
    await client.query("BEGIN");

    const testId = Number(test_id);
    const questionIds = Array.isArray(question_ids)
      ? question_ids.map((id) => Number(id))
      : [];

    if (!testId || questionIds.length === 0) {
      throw new Error("Invalid test_id or question_ids");
    }

    // Kiểm tra test tồn tại
    const test = await TestsModel.getTestById(testId, { includeDrafts: true });
    if (!test) {
      throw new Error("TEST_NOT_FOUND");
    }

    await assertTestsEditable(client, [testId]);

    // Lấy thứ tự hiện tại trong test
    const maxOrderRes = await client.query(
      `SELECT COALESCE(MAX(order_in_test), 0) AS max_order FROM test_questions WHERE test_id = $1`,
      [testId]
    );
    let startOrder = Number(maxOrderRes.rows[0].max_order) || 0;

    // Kiểm tra các câu hỏi có tồn tại và câu nào đã thuộc chính đề thi này
    const uniqueIds = [...new Set(questionIds)];
    const checkResult = await client.query(
      `SELECT q.question_id,
              EXISTS (
                SELECT 1 FROM test_questions tq
                WHERE tq.test_id = $2 AND tq.question_id = q.question_id
              ) AS in_this_test
       FROM questions q
       WHERE q.question_id = ANY($1::integer[])`,
      [uniqueIds, testId]
    );

    const foundSet = new Set(checkResult.rows.map((r) => r.question_id));
    const assignedIds = [];
    const alreadyAssigned = [];
    const notFound = uniqueIds.filter((id) => !foundSet.has(id));

    for (const q of checkResult.rows) {
      if (q.in_this_test) {
        alreadyAssigned.push(q.question_id);
      } else {
        assignedIds.push(q.question_id);
      }
    }

    // Gán các câu hỏi hợp lệ vào bảng trung gian test_questions (hỗ trợ 1 câu thuộc nhiều đề)
    for (let i = 0; i < assignedIds.length; i++) {
      await client.query(
        `INSERT INTO test_questions (test_id, question_id, order_in_test)
         VALUES ($1, $2, $3)
         ON CONFLICT (test_id, question_id) DO NOTHING`,
        [testId, assignedIds[i], startOrder + i + 1]
      );
    }

    // Cập nhật total_questions
    const totalRes = await client.query(
      `SELECT COUNT(*)::int AS total FROM test_questions WHERE test_id = $1`,
      [testId]
    );
    const total = totalRes.rows[0].total;
    await client.query(
      `UPDATE tests SET total_questions = $1 WHERE test_id = $2`,
      [total, testId]
    );

    await client.query("COMMIT");

    return {
      assigned: assignedIds.length,
      alreadyAssigned: alreadyAssigned.length,
      notFound: notFound.length,
      totalQuestions: total,
    };
  } catch (e) {
    await client.query("ROLLBACK");
    throw e;
  } finally {
    client.release();
  }
}

// Gỡ câu hỏi khỏi đề thi (chỉ xóa liên kết trong test_questions, giữ nguyên câu hỏi gốc)
async function adminRemoveQuestionFromTest(test_id, question_id) {
  const testId = Number(test_id);
  const questionId = Number(question_id);
  if (!Number.isInteger(testId) || !Number.isInteger(questionId)) {
    throw Object.assign(new Error("Invalid test_id or question_id"), { status: 400 });
  }
  return withContentTransaction(async (client) => {
    await assertTestsEditable(client, [testId]);
    const deleted = await client.query(
      `DELETE FROM test_questions WHERE test_id = $1 AND question_id = $2 RETURNING question_id`,
      [testId, questionId]
    );
    if (!deleted.rowCount) {
      throw Object.assign(new Error("Câu hỏi không thuộc đề thi này."), { status: 404 });
    }
    const totalRes = await client.query(
      `SELECT COUNT(*)::int AS total FROM test_questions WHERE test_id = $1`,
      [testId]
    );
    const total = totalRes.rows[0].total;
    await client.query(`UPDATE tests SET total_questions = $1, updated_at = CURRENT_TIMESTAMP WHERE test_id = $2`, [
      total,
      testId,
    ]);
    return { removed: true, test_id: testId, question_id: questionId, totalQuestions: total };
  });
}

// =====================
// ADMIN: Test Attempts Management
// =====================
async function adminGetAllAttempts({
  page = 1,
  limit = 20,
  test_id,
  user_id,
  date_from,
  date_to,
}) {
  const offset = (page - 1) * limit;

  let whereConditions = ["uta.is_completed = true"];
  let params = [];
  let paramCount = 0;

  // Only add test_id filter if it's a valid number
  if (test_id !== undefined && test_id !== null && test_id !== "") {
    const testIdNum = parseInt(test_id, 10);
    if (!isNaN(testIdNum)) {
      paramCount++;
      whereConditions.push(`uta.test_id = $${paramCount}`);
      params.push(testIdNum);
    }
  }

  // Only add user_id filter if it's a valid number
  if (user_id !== undefined && user_id !== null && user_id !== "") {
    const userIdNum = parseInt(user_id, 10);
    if (!isNaN(userIdNum)) {
      paramCount++;
      whereConditions.push(`uta.user_id = $${paramCount}`);
      params.push(userIdNum);
    }
  }

  if (date_from) {
    paramCount++;
    whereConditions.push(`uta.start_time >= $${paramCount}`);
    params.push(date_from);
  }

  if (date_to) {
    paramCount++;
    whereConditions.push(`uta.start_time <= $${paramCount}`);
    params.push(date_to);
  }

  const whereClause =
    whereConditions.length > 0 ? "WHERE " + whereConditions.join(" AND ") : "";

  // Get total count
  const countQuery = `
    SELECT COUNT(*) as total
    FROM user_test_attempts uta
    ${whereClause}
  `;
  const countResult = await pool.query(countQuery, params);
  const total = parseInt(countResult.rows[0].total);

  // Get paginated data
  params.push(limit, offset);
  const dataQuery = `
    SELECT 
      uta.attempt_id,
      uta.user_id,
      u.full_name,
      u.email,
      uta.test_id,
      t.test_name,
      uta.start_time,
      uta.end_time,
      uta.total_correct,
      uta.total_questions,
      uta.score,
      CASE WHEN uta.is_completed THEN (uta.grading_result->'toeic'->>'total')::integer END AS toeic_estimated_total,
      uta.time_spent,
      uta.is_completed
    FROM user_test_attempts uta
    JOIN "User" u ON uta.user_id = u.user_id
    JOIN tests t ON uta.test_id = t.test_id
    ${whereClause}
    ORDER BY uta.start_time DESC
    LIMIT $${paramCount + 1} OFFSET $${paramCount + 2}
  `;

  const dataResult = await pool.query(dataQuery, params);

  return {
    attempts: dataResult.rows,
    total,
    page,
    limit,
    totalPages: Math.ceil(total / limit),
  };
}

module.exports = {
  // Student
  listTests,
  getFullTestForStudent,
  startAttempt,
  submitAnswer,
  finishAttempt,
  getAttemptResults,
  getUserAttempts,

  // Admin
  adminListTests,
  adminGetTestDetails,
  adminCreateTest,
  adminCreateTestWithQuestions,
  adminCreateFullTest,
  adminCreateMiniTest,
  adminAutoGenerateQuestions,
  adminUpdateTest,
  adminDeleteTest,
  adminGetStatistics,
  adminGetAvailability,
  adminGetFullTestAvailability,
  adminGetAllAttempts,
  adminGetAttemptResults,
  adminGetUnassignedQuestions,
  adminAssignQuestionsToTest,
  adminRemoveQuestionFromTest,
};
