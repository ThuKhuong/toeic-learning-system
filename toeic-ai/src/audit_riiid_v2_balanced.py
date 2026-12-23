"""Fixed follow-up on new Riiid learners with seven-Part coverage. No fitting.

Pass 1 reads metadata ONLY; uniform reservoir sampling among coverage-eligible users.
Pass 2 reads true labels only after IDs and protocol have been frozen.
"""
from datetime import datetime, timezone
import json
from pathlib import Path
import random
import uuid

import joblib
import numpy as np
import pandas as pd

from audit_riiid_v2_parts import (ROOT, EXTERNAL, SEED, SAMPLE_SIZES, sha, replay, predict,
                                  freeze_profiles, rolling_audit, rank_audit)
from evaluate_new_users import prepare

SAMPLE_SIZE = 100
COVERAGE_MINIMUM = 20
CHUNK = 1_000_000
META_COLUMNS = ['row_id','user_id','timestamp','content_id','content_type_id','task_container_id']


def coverage_only(frame, parts, minimum=COVERAGE_MINIMUM):
    if 'answered_correctly' in frame.columns:
        raise ValueError('Selection must not inspect labels')
    if len(frame) < 14*minimum:
        return False
    ordered=frame.sort_values(['timestamp','row_id'],kind='stable')
    ids=ordered.content_id.to_numpy()
    types=ordered.content_type_id.to_numpy()
    containers=ordered.task_container_id.to_numpy()
    boundary=np.ones(len(frame),dtype=bool)
    boundary[1:]=(containers[1:]!=containers[:-1])|(types[1:]!=types[:-1])
    groups=np.cumsum(boundary)
    q=types==0
    items=ids[q]
    p=parts[items]
    if (p<1).any() or (p>7).any():
        raise ValueError('Question metadata missing')
    if (np.bincount(p,minlength=8)[1:8] < 2*minimum).any():
        return False
    qgroups=groups[q]
    unique=np.unique(qgroups)
    if len(unique)<2:
        return False
    index=min(max(int(np.floor(len(unique)*.8)),1),len(unique)-1)
    cutoff=unique[index]
    history=np.unique(items[qgroups<cutoff])
    future=items[qgroups>=cutoff]
    future=np.unique(future[~np.isin(future,history)])
    return bool((np.bincount(parts[history],minlength=8)[1:8]>=minimum).all() and
                (np.bincount(parts[future],minlength=8)[1:8]>=minimum).all())


def iter_users(source):
    """Riiid file is user-contiguous; fail rather than silently use incomplete histories."""
    carry=None
    last_finished=-1
    for i,chunk in enumerate(pd.read_csv(source,usecols=META_COLUMNS,chunksize=CHUNK),1):
        if not chunk.user_id.is_monotonic_increasing:
            raise ValueError('Source user order is not contiguous/ascending')
        if carry is not None:
            if chunk.user_id.iloc[0] < carry.user_id.iloc[0]:
                raise ValueError('Source user crosses ordering boundary')
            chunk=pd.concat([carry,chunk],ignore_index=True)
        last=chunk.user_id.iloc[-1]
        carry=chunk.loc[chunk.user_id.eq(last)]
        complete=chunk.loc[chunk.user_id.ne(last)]
        for user,frame in complete.groupby('user_id',sort=False):
            if user<=last_finished:
                raise ValueError('Repeated or out-of-order learner')
            last_finished=user
            yield int(user),frame
        if i%10==0:
            print(f'Metadata-only pass: {i} million source rows scanned',flush=True)
    if carry is not None:
        yield int(carry.user_id.iloc[0]),carry


def main():
    run_id=datetime.now(timezone.utc).strftime('%Y-%m-%dT%H-%M-%SZ')+'_'+uuid.uuid4().hex[:8]
    out=ROOT/'reports/riiid_v2_balanced_validation'/run_id
    private=ROOT.parent/'toeic_be/private/ai/riiid-v2-balanced-validation'/run_id
    out.mkdir(parents=True,exist_ok=False);private.mkdir(parents=True,exist_ok=False)
    source=ROOT/'data/train.csv'
    files=[source,ROOT/'models/v2/lightgbm_v2.joblib',ROOT/'models/v3_app_shadow/model.joblib',
           ROOT/'data/prepared_v2.csv',ROOT/'data/prepared_sample.csv',ROOT/'data/sample_users_v2.json',ROOT/'data/questions.csv',
           EXTERNAL/'manifest.json',Path(__file__),ROOT/'src/audit_riiid_v2_parts.py',ROOT/'src/evaluate_new_users.py',ROOT/'src/train_experiment.py']
    before={f.relative_to(ROOT).as_posix():sha(f) for f in files}
    protocol=dict(version='riiid_v2_balanced_new_learners_v1',created_at=datetime.now(timezone.utc).isoformat(),
        seed=SEED,sample_size=SAMPLE_SIZE,selection='uniform reservoir from all coverage-eligible unseen learners; no labels in pass 1',
        eligibility=f'At least {COVERAGE_MINIMUM} distinct warmup and {COVERAGE_MINIMUM} new held-out items in EACH of seven Parts',
        split='First 80% whole groups warmup, remaining 20% held out',primary_target_questions_per_part=10,
        fixed_sensitivity=list(SAMPLE_SIZES),primary_metric='macro learner pairwise ranking loss delta V2 minus Laplace',
        profile_contract='single cutoff before heldout; V2 app-missing-time input; no outcome used in profile',
        training_calls=0,database_connections=0,production_ai_enabled=False,source_sha256=before,
        limitations=['Selected high-coverage active learners, not random general learners or app users.',
            'Observed mini-sample Part rates are not latent ability ground truth.',
            'Fixed follow-up after exploratory results; no model/threshold tuning. No guaranteed favourable result.'])
    (out/'protocol.json').write_text(json.dumps(protocol,indent=2)+'\n',encoding='utf-8')
    training=pd.read_csv(ROOT/'data/prepared_v2.csv')
    excluded=set(training.user_id)|set(pd.read_csv(ROOT/'data/prepared_sample.csv',usecols=['user_id']).user_id)
    excluded.update(json.loads((ROOT/'data/sample_users_v2.json').read_text())['selected_user_ids'])
    excluded.update(json.loads((EXTERNAL/'manifest.json').read_text())['selected_user_ids'])
    metadata=pd.read_csv(ROOT/'data/questions.csv')
    parts=np.zeros(int(metadata.question_id.max())+1,dtype=np.int8)
    parts[metadata.question_id.to_numpy()]=metadata.part.to_numpy()
    rng=random.Random(SEED);selected=[];eligible=0;scanned=0
    for user,frame in iter_users(source):
        scanned+=1
        if user in excluded or not coverage_only(frame,parts):
            continue
        eligible+=1
        if len(selected)<SAMPLE_SIZE:
            selected.append(user)
        else:
            j=rng.randrange(eligible)
            if j<SAMPLE_SIZE:
                selected[j]=user
    selected=set(selected)
    if not selected:
        raise ValueError('No learners meet fixed coverage; do not relax criterion after looking at outcomes')
    selection=dict(selected_user_ids=sorted(selected),eligible_candidates=eligible,scanned_learners=scanned,
                   excluded_learners=len(excluded),label_columns_read_during_selection=False)
    (private/'selection.json').write_text(json.dumps(selection,indent=2)+'\n',encoding='utf-8')
    print(f'SELECTION_FROZEN: {len(selected)} of {eligible} eligible learners; extracting labels now',flush=True)
    pieces=[]
    cols=META_COLUMNS+['answered_correctly','prior_question_elapsed_time']
    for i,chunk in enumerate(pd.read_csv(source,usecols=cols,chunksize=CHUNK),1):
        picked=chunk.loc[chunk.user_id.isin(selected)]
        if not picked.empty:
            pieces.append(picked)
        if i%20==0:
            print(f'Extraction pass: {i} million rows scanned',flush=True)
    raw=pd.concat(pieces,ignore_index=True)
    if set(raw.user_id)!=selected or selected&excluded or set(raw.row_id)&set(training.row_id):
        raise ValueError('Cohort extraction/overlap mismatch')
    raw.to_csv(private/'raw_histories.csv',index=False)
    data,short=prepare(raw,metadata)
    if short or set(data.user_id)!=selected:
        raise ValueError('Previously selected learners cannot be replaced based on outcomes')
    model=joblib.load(ROOT/'models/v2/lightgbm_v2.joblib')
    train=training.loc[training.split.eq('train')]
    priors={int(p):(g.answered_correctly.sum()+1)/(len(g)+2) for p,g in train.groupby('part')}
    frame=replay(data,model['feature_config'])
    rolling,_=rolling_audit(model,frame,frame.evaluate_tail,priors)
    profiles=freeze_profiles(frame,frame.evaluate_tail,model['feature_config'],priors)
    profiles['v2']=predict(model,profiles)
    profiles.to_json(private/'profiles.json',orient='records',indent=2)
    ranking=[]
    for n in SAMPLE_SIZES:
        result,records=rank_audit(profiles,n)
        ranking.append(result)
        pd.DataFrame(records).to_csv(private/f'learner_metrics_n{n}.csv',index=False)
    after={f.relative_to(ROOT).as_posix():sha(f) for f in files}
    if before!=after:
        raise RuntimeError('Source/model/evaluator changed during audit')
    report=dict(version=protocol['version'],selected_learners=len(selected),eligible_candidates=eligible,scanned_learners=scanned,
        user_overlap_with_previous_samples=0,row_overlap_with_training=0,source_rows=len(frame),rolling=rolling,ranking=ranking,
        training_calls=0,database_connections=0,preservation_verified=True,production_ai_enabled=False)
    (out/'report.json').write_text(json.dumps(report,indent=2,allow_nan=False)+'\n',encoding='utf-8')
    (out/'manifest.json').write_text(json.dumps(dict(source_sha256=after,report_sha256=sha(out/'report.json'),
        selection_sha256=sha(private/'selection.json'),private_outputs=private.relative_to(ROOT.parent).as_posix(),
        training_calls=0,database_connections=0,production_ai_enabled=False),indent=2)+'\n',encoding='utf-8')
    lines=['# Kiểm định V2 trên người Riiid mới có đủ bảy Part','',
        f'Chọn {len(selected)} người từ {eligible} ứng viên đủ độ phủ, bằng metadata trước khi đọc đáp án; không trùng các mẫu trước.',
        'Không train hoặc sửa model. Đây là cohort người luyện tích cực trong cùng nguồn Riiid, chưa đại diện người dùng app.', '',
        '| Cấu hình | Hồ sơ đủ 7 Part | Loss V2 | Loss Laplace | Delta V2–Laplace | CI bootstrap 95% |',
        '|---|---:|---:|---:|---:|---|']
    for r in ranking:
        c=r['cohorts']['all_seven_parts'];d=c['paired_comparisons']['laplace']
        lines.append(f"| {r['history_minimum_distinct']} câu/Part | {c['learners']} | {c['methods']['v2']['macro_pairwise_loss']:.6f} | {c['methods']['laplace']['macro_pairwise_loss']:.6f} | {d['delta_v2_minus_baseline']:.6f} | {d['paired_learner_bootstrap_95']} |")
    lines+=['','## Giới hạn','',
        '- Cấu hình chính là 10 câu mục tiêu/Part; 5 và 20 là sensitivity cố định, không chọn cấu hình thắng.',
        '- So thứ hạng hiệu suất trên câu giữ lại, không có nhãn mạnh/yếu chuẩn và chưa chuẩn hóa độ khó giữa Part.',
        '- Người được chọn dựa trên nhiều lịch sử ở cả bảy Part, nên không đại diện cold-start hoặc mọi người học.',
        '- Tương quan câu/bundle giữa người chưa được loại hết bởi bootstrap theo người. Kiểm định nhiều cấu hình/baseline cần diễn giải thận trọng.',
        '- Không bật nhãn/gợi ý AI cho người thật. Dữ liệu app và hiệu quả luyện tập vẫn cần kiểm định riêng.']
    (out/'SUMMARY.md').write_text('\n'.join(lines)+'\n',encoding='utf-8')
    print('OUTPUT='+str(out),flush=True)


if __name__=='__main__':
    main()
