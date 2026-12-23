const fs = require('node:fs');
const path = require('node:path');
const pool = require('../db');

(async () => {
  try {
    const sql = fs.readFileSync(
      path.join(__dirname, '../database/migrations/20261217_test_questions.sql'),
      'utf8'
    );
    await pool.query(sql);
    const { rows } = await pool.query(
      'SELECT COUNT(*)::int AS total_links, COUNT(DISTINCT test_id)::int AS total_tests, COUNT(DISTINCT question_id)::int AS total_questions FROM test_questions'
    );
    console.log('test_questions migration applied successfully:', rows[0]);
  } finally {
    await pool.end();
  }
})().catch((error) => {
  console.error('Migration failed:', error.message);
  process.exitCode = 1;
});
