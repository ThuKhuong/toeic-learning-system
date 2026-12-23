"""Build a frozen 69-edge UI package, without DB access or approval decisions."""
import csv
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
AI = ROOT / 'toeic-ai'


def csv_rows(path):
    with path.open(encoding='utf-8-sig', newline='') as f:
        return list(csv.DictReader(f))


def main():
    review = csv_rows(AI / 'QUESTION_KC_REVIEW.csv')
    proposal = csv_rows(AI / 'question_skill_mapping_proposal.csv')
    ids = {r['mapping_id'] for r in review}
    mappings = [{**r, 'question_id': int(r['question_id'])} for r in proposal if r['mapping_id'] in ids]
    assert len(mappings) == len(ids) == 69
    qids = {m['question_id'] for m in mappings}
    snapshot = json.loads((AI / 'reports/taxonomy_v1/source_snapshot.json').read_text(encoding='utf-8'))
    names = ['KNOWLEDGE_TAXONOMY.md', 'knowledge_components.csv', 'question_skill_mapping_proposal.csv', 'TAXONOMY_COVERAGE_REPORT.md']
    bundle_hash = hashlib.sha256(b''.join((AI / n).read_bytes() for n in names)).hexdigest()
    meta = json.loads((AI / 'reports/mapping_review_v1/package_validation.json').read_text(encoding='utf-8'))
    assert bundle_hash == meta['source_bundle_sha256']
    data = dict(format_version=1, source_bundle_sha256=bundle_hash, taxonomy_version='toeic_kc_v1_proposal',
                priority_question_ids=[48, 58, 42, 64, 38, 57, 59, 671, 674], mappings=mappings,
                questions=[q for q in snapshot['questions'] if q['question_id'] in qids],
                components=csv_rows(AI / 'knowledge_components.csv'), analysis=review)
    assert len(data['questions']) == 66
    out = ROOT / 'toeic_admin_vite/scripts/legacy/mapping-review/questionKcReview.json'
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(data, ensure_ascii=False, separators=(',', ':')) + '\n', encoding='utf-8')
    print('Built 69 mappings / 66 questions / 45 KC; zero decisions.')


if __name__ == '__main__':
    main()
