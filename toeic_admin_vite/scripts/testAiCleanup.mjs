// Product-boundary checks. No browser state, network, database, or training.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const app = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const read = file => fs.readFileSync(path.join(app, file), 'utf8');
test('retired KC and Node-training pages are removed from the product, including deep routes', () => {
  const router = read('src/App.jsx'), menu = read('src/layouts/MainLayout.jsx');
  for (const value of ['MappingReview', 'mapping-review', 'AIAssessment']) {
    assert.ok(!router.includes(value), `Retired router reference ${value}`);
    assert.ok(!menu.includes(value), `Retired menu reference ${value}`);
  }
  for (const file of ['src/pages/MappingReview.jsx', 'src/pages/MappingReview.css', 'src/pages/AIAssessment.jsx', 'src/review/reviewStore.js']) {
    assert.equal(fs.existsSync(path.join(app, file)), false, file);
  }
  assert.match(router, /path="learning-assessment"/);
});
test('only the canonical admin entry is launchable; offline validation still exists', () => {
  const scripts = JSON.parse(read('package.json')).scripts;
  for (const name of ['dev:assessment', 'build:assessment', 'preview:assessment', 'review:package', 'test:review:browser']) assert.equal(scripts[name], undefined);
  for (const file of ['vite.assessment.config.js', 'assessment-mvp/index.html', 'src/assessmentMvp/main.jsx', 'src/assessmentMvp/AssessmentApp.jsx']) assert.equal(fs.existsSync(path.join(app, file)), false, file);
  assert.equal(scripts.dev, 'vite');
  assert.ok(fs.existsSync(path.join(app, 'scripts/legacy/mapping-review/reviewWorkflow.js')));
  assert.ok(fs.existsSync(path.join(app, 'scripts/legacy/mapping-review/questionKcReview.json')));
});
test('production source does not import the frozen KC package or clear historical IndexedDB decisions', () => {
  function visit(folder) {
    for (const entry of fs.readdirSync(folder, { withFileTypes: true })) {
      const file = path.join(folder, entry.name);
      if (entry.isDirectory()) visit(file);
      else if (/\.(js|jsx)$/.test(entry.name)) {
        const text = fs.readFileSync(file, 'utf8');
        assert.ok(!/reviewWorkflow|questionKcReview|toeic_mapping_review_v1|deleteDatabase/.test(text), file);
      }
    }
  }
  visit(path.join(app, 'src'));
});
