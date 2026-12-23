const fs = require('node:fs');
const path = require('node:path');
const pool = require('../db');

(async () => {
  try {
    const migration = path.join(__dirname, '../database/migrations/20261222_vocabulary_soft_delete.sql');
    await pool.query(fs.readFileSync(migration, 'utf8'));
    console.log('Vocabulary soft-delete migration applied.');
  } finally {
    await pool.end();
  }
})().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});
