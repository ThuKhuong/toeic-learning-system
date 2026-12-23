"""Read-only source-data audit. No training, database, API or historical overwrite."""
from datetime import datetime, timezone
from pathlib import Path
import hashlib
import json
import platform
import uuid

import joblib
import numpy as np
import pandas as pd

# Reuse pure metrics and external-learner preparation; neither module runs main on import.
from train_experiment import metrics
from evaluate_new_users import prepare as prepare_external

ROOT = Path(__file__).resolve().parents[1]
EXTERNAL = ROOT / 'experiments/new_users_20261105T082014Z_70cb25fe'
SEED = 20261120
SAMPLE_SIZES = (5, 10, 20)  # primary 10, fixed sensitivity 5 and 20; never select best result.
MODEL_KEYS = ('v2', 'laplace', 'raw_accuracy', 'part_train_prior')


def sha(file):
    result = hashlib.sha256()
    with Path(file).open('rb') as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b''):
            result.update(block)
    return result.hexdigest()


def replay(data, config):
    """History commits after a complete group. Target/group labels never enter their own features."""
    data = data.sort_values(['user_id', 'timestamp', 'row_id'], kind='stable').copy()
    if not data.row_id.is_unique or not data.answered_correctly.isin([0, 1]).all():
        raise ValueError('Duplicate rows or invalid labels')
    if data.groupby('group_id').user_id.nunique().gt(1).any():
        raise ValueError('A group belongs to several learners')
    groups = data.groupby(['user_id', 'group_id'], sort=False).answered_correctly.agg(['size', 'sum']).reset_index()
    groups['attempt_count'] = groups.groupby('user_id')['size'].cumsum() - groups['size']
    before = groups.groupby('user_id')['sum'].cumsum() - groups['sum']
    groups['user_acc'] = (before + 1) / (groups.attempt_count + 2)
    data = data.merge(groups[['user_id', 'group_id', 'attempt_count', 'user_acc']], on=['user_id', 'group_id'], validate='many_to_one')
    groups = data.groupby(['user_id', 'part', 'group_id'], sort=False).answered_correctly.agg(['size', 'sum']).reset_index()
    groups['user_part_count'] = groups.groupby(['user_id', 'part'])['size'].cumsum() - groups['size']
    before = groups.groupby(['user_id', 'part'])['sum'].cumsum() - groups['sum']
    groups['user_part_acc'] = (before + 1) / (groups.user_part_count + 2)
    data = data.merge(groups[['user_id', 'part', 'group_id', 'user_part_count', 'user_part_acc']], on=['user_id', 'part', 'group_id'], validate='many_to_one')
    elapsed = pd.to_numeric(data.prior_question_elapsed_time, errors='coerce')
    elapsed = elapsed.where(np.isfinite(elapsed) & elapsed.ge(0))
    data['elapsed_time_missing'] = elapsed.isna().astype(int)
    data['prior_elapsed_seconds'] = elapsed.fillna(config['elapsed_median_ms']) / 1000
    return data


def predict(saved, frame):
    columns = saved['feature_columns']
    if not np.isfinite(frame[columns].to_numpy(dtype=float)).all():
        raise ValueError('Nonfinite input')
    model = saved['model']
    p = model.predict_proba(frame[columns])[:, list(model.classes_).index(1)]
    if not np.isfinite(p).all() or not ((0 <= p) & (p <= 1)).all():
        raise ValueError('Invalid probability')
    return p


def interval(values):
    values = np.asarray(values, dtype=float)
    if len(values) < 2:
        return None
    rng = np.random.default_rng(SEED)
    draws = rng.integers(0, len(values), size=(1000, len(values)))
    return np.quantile(values[draws].mean(axis=1), [.025, .975]).tolist()


def calibration(labels, p):
    labels, p = np.asarray(labels), np.asarray(p)
    bins = []
    for i in range(10):
        mask = np.minimum((p * 10).astype(int), 9) == i
        if mask.any():
            bins.append(dict(bin=i, n=int(mask.sum()), probability=float(p[mask].mean()), observed=float(labels[mask].mean())))
    return dict(bins=bins, ece=sum(b['n'] * abs(b['probability'] - b['observed']) for b in bins) / len(p) if len(p) else None)


def rolling_audit(saved, data, tail, train_prior):
    target = data.loc[tail].copy()
    app = target.copy()
    app['prior_elapsed_seconds'] = saved['feature_config']['elapsed_median_ms'] / 1000
    app['elapsed_time_missing'] = 1
    probabilities = {'source_time': predict(saved, target), 'app_missing_time': predict(saved, app),
                     'laplace': target.user_part_acc.to_numpy(),
                     'part_train_prior': target.part.map(train_prior).to_numpy()}
    output = {}
    for name, p in probabilities.items():
        output[name] = dict(overall=metrics(target.answered_correctly, p),
                            calibration=calibration(target.answered_correctly, p), by_part=[])
        for part in range(1, 8):
            mask = target.part.eq(part).to_numpy()
            output[name]['by_part'].append(dict(part=part, **metrics(target.loc[mask, 'answered_correctly'], p[mask])))
    deltas = []
    y = target.answered_correctly.to_numpy()
    def loss(p):
        p = np.clip(p, 1e-15, 1-1e-15)
        return -(y*np.log(p)+(1-y)*np.log(1-p))
    for name in ('source_time', 'app_missing_time'):
        frame = pd.DataFrame({'user': target.user_id.to_numpy(), 'delta': loss(probabilities[name])-loss(probabilities['laplace'])})
        by_user = frame.groupby('user').delta.mean()
        deltas.append(dict(model=name, learners=len(by_user), macro_log_loss_delta=float(by_user.mean()),
                           paired_learner_delta_95=interval(by_user.to_numpy())))
    return dict(rows=len(target), learners=int(target.user_id.nunique()), methods=output, paired_comparisons=deltas), probabilities


def freeze_profiles(data, tail, config, train_prior):
    """One cutoff per learner, before their first held-out group; inputs frozen for all Parts."""
    profiles = []
    for user, frame in data.groupby('user_id', sort=False):
        selected = frame.loc[tail.loc[frame.index]]
        if selected.empty:
            continue
        cutoff = selected.group_id.iloc[0]
        h = frame.loc[frame.group_id < cutoff]
        future = selected.loc[~selected.content_id.isin(set(h.content_id))].drop_duplicates('content_id', keep='first')
        total, correct = len(h), int(h.answered_correctly.sum())
        for part in range(1, 8):
            hp = h.loc[h.part.eq(part)]
            hp_first = hp.drop_duplicates('content_id', keep='first')
            target = future.loc[future.part.eq(part)].head(max(SAMPLE_SIZES))
            n, c = len(hp), int(hp.answered_correctly.sum())
            profiles.append(dict(user_id=int(user), part=part, history_answers=n, distinct_history=len(hp_first),
                history_first_correct=int(hp_first.answered_correctly.sum()), available_target=len(target),
                target_labels=target.answered_correctly.astype(int).tolist(), target_row_ids=target.row_id.astype(int).tolist(),
                target_item_ids=target.content_id.astype(int).tolist(),
                history_item_ids=hp_first.content_id.astype(int).tolist(),
                target_group_ids=target.group_id.astype(int).tolist(), cutoff_group=int(cutoff),
                target_last_timestamp=int(target.timestamp.max()) if len(target) else None,
                cutoff_timestamp=int(selected.timestamp.iloc[0]),
                user_acc=(correct+1)/(total+2), user_part_acc=(c+1)/(n+2),
                attempt_count=total, user_part_count=n, prior_elapsed_seconds=config['elapsed_median_ms']/1000,
                elapsed_time_missing=1, laplace=(c+1)/(n+2), raw_accuracy=c/n if n else None,
                part_train_prior=train_prior[part]))
    return pd.DataFrame(profiles)


def wilson(correct, n):
    if not n:
        return None
    z = 1.959963984540054
    p, d = correct/n, 1+z*z/n
    center = (p+z*z/(2*n))/d
    half = z*np.sqrt(p*(1-p)/n+z*z/(4*n*n))/d
    return (max(0., center-half), min(1., center+half))


def pair_loss(p, truth):
    sign, target = np.sign(p), np.sign(truth)
    return .5 if sign == 0 else float(sign != target)


def rank_audit(profiles, minimum):
    eligible = profiles.loc[(profiles.distinct_history >= minimum) & (profiles.available_target >= minimum)].copy()
    eligible['observed'] = eligible.target_labels.map(lambda xs: sum(xs[:minimum])/minimum)
    eligible['observed_ci'] = eligible.target_labels.map(lambda xs: wilson(sum(xs[:minimum]), minimum))
    records = []
    for user, frame in eligible.groupby('user_id'):
        if len(frame) < 2:
            continue
        methods = {k: dict(losses=[], priority_regret=None) for k in MODEL_KEYS}
        parts = frame.to_dict('records')
        separated, selective_losses = 0, []
        for i, a in enumerate(parts):
            for b in parts[i+1:]:
                delta = a['observed']-b['observed']
                if delta == 0:
                    continue
                for k in MODEL_KEYS:
                    methods[k]['losses'].append(pair_loss(a[k]-b[k], delta))
                if a['observed_ci'][0] > b['observed_ci'][1] or b['observed_ci'][0] > a['observed_ci'][1]:
                    separated += 1
                ca, cb = wilson(a['history_first_correct'], a['distinct_history']), wilson(b['history_first_correct'], b['distinct_history'])
                if ca[0] > cb[1] or cb[0] > ca[1]:
                    observed_sign = np.sign(a['history_first_correct']/a['distinct_history'] - b['history_first_correct']/b['distinct_history'])
                    if observed_sign == np.sign(a['v2']-b['v2']) and observed_sign != 0:
                        selective_losses.append(pair_loss(a['v2']-b['v2'], delta))
        for k in MODEL_KEYS:
            # All tied minima are included; never resolve ties by best observed outcome.
            minimum_p = frame[k].min()
            choices = frame.loc[np.isclose(frame[k], minimum_p, rtol=0, atol=1e-12), 'observed']
            methods[k]['priority_regret'] = float(choices.mean()-frame.observed.min())
        records.append(dict(user_id=int(user), parts=len(frame), full_seven=len(frame)==7, compared_pairs=len(methods['v2']['losses']),
            separated_target_pairs=separated, selective_pair_count=len(selective_losses), selective_loss=float(np.mean(selective_losses)) if selective_losses else None,
            **{k+'_loss': float(np.mean(v['losses'])) if v['losses'] else None for k,v in methods.items()},
            **{k+'_regret': v['priority_regret'] for k,v in methods.items()}))
    output = dict(history_minimum_distinct=minimum, target_first_new_questions=minimum,
                  eligible_person_parts=len(eligible), eligible_users_any=int(eligible.user_id.nunique()), cohorts={})
    for cohort, full in [('at_least_two_parts', False), ('all_seven_parts', True)]:
        rs = [r for r in records if not full or r['full_seven']]
        item = dict(learners=len(rs), paired_rank_eligible_learners=sum(r['v2_loss'] is not None for r in rs), methods={}, paired_comparisons={},
                    compared_pairs=sum(r['compared_pairs'] for r in rs), separated_target_pairs=sum(r['separated_target_pairs'] for r in rs))
        for k in MODEL_KEYS:
            losses = [r[k+'_loss'] for r in rs if r[k+'_loss'] is not None]
            errors = eligible if not full else eligible.loc[eligible.user_id.isin([r['user_id'] for r in rs])]
            # At least-two cohort excludes single-Part learners from the MAE comparison too.
            errors = errors.loc[errors.user_id.isin([r['user_id'] for r in rs])]
            mae = (errors[k]-errors.observed).abs().groupby(errors.user_id).mean()
            item['methods'][k] = dict(macro_pairwise_loss=float(np.mean(losses)) if losses else None,
                macro_priority_regret=float(np.mean([r[k+'_regret'] for r in rs])) if rs else None,
                macro_mae=float(mae.mean()) if len(mae) else None)
        for baseline in MODEL_KEYS[1:]:
            delta = [r['v2_loss']-r[baseline+'_loss'] for r in rs if r['v2_loss'] is not None]
            item['paired_comparisons'][baseline] = dict(delta_v2_minus_baseline=float(np.mean(delta)) if delta else None,
                paired_learner_bootstrap_95=interval(delta))
        item['hybrid_diagnostic'] = dict(compared_pairs=sum(r['selective_pair_count'] for r in rs),
            macro_selected_loss=float(np.mean([r['selective_loss'] for r in rs if r['selective_loss'] is not None])) if any(r['selective_loss'] is not None for r in rs) else None,
            note='Agreement gate only abstains; accepted directions match first-history ordering. Selective accuracy is not proof AI improves full ranking.')
        output['cohorts'][cohort] = item
    output['by_part'] = []
    for part in range(1,8):
        p = eligible.loc[eligible.part.eq(part)]
        output['by_part'].append(dict(part=part,learners=len(p),methods={k:dict(mae=float((p[k]-p.observed).abs().mean()) if len(p) else None,
            rmse=float(np.sqrt(((p[k]-p.observed)**2).mean())) if len(p) else None) for k in MODEL_KEYS}))
    return output, records


def main():
    run_id = datetime.now(timezone.utc).strftime('%Y-%m-%dT%H-%M-%SZ')+'_'+uuid.uuid4().hex[:8]
    out = ROOT/'reports/riiid_v2_part_validation'/run_id
    private = ROOT.parent/'toeic_be/private/ai/riiid-v2-part-validation'/run_id
    out.mkdir(parents=True, exist_ok=False)
    private.mkdir(parents=True, exist_ok=False)
    files = [ROOT/'models/v2/lightgbm_v2.joblib', ROOT/'models/v3_app_shadow/model.joblib',
        ROOT/'data/prepared_v2.csv',ROOT/'data/features_v2.csv',ROOT/'data/questions.csv',ROOT/'data/sample_users_v2.json',ROOT/'data/prepared_sample.csv',
        EXTERNAL/'raw_histories.csv',EXTERNAL/'manifest.json',ROOT/'src/audit_riiid_v2_parts.py',ROOT/'src/train_experiment.py',
        ROOT/'src/evaluate_new_users.py',ROOT/'src/train_baseline_v2.py',ROOT/'src/build_features_v2.py',ROOT/'src/prepare_data_v2.py',
        ROOT/'reports/v2/lightgbm_test_predictions.csv',EXTERNAL/'predictions.csv']
    before = {f.relative_to(ROOT).as_posix():sha(f) for f in files}
    protocol = dict(version='riiid_v2_part_profile_exploratory_v1',created_at=datetime.now(timezone.utc).isoformat(),
        status='fixed_before_new_ranking_results',primary_cohort='external_500_new_learners_already_inspected_for_binary_prediction',
        primary_minimum=10,sensitivity_minima=list(SAMPLE_SIZES),history='before first held-out group; single cutoff per learner for all Parts',
        target='first N unique held-out questions not encountered in warmup, per Part',
        primary_ranking='macro per-learner pairwise inversion loss; observed ties excluded, predicted ties half loss',
        baselines=['laplace personal Part history','raw personal Part accuracy','training-only population Part prior'],
        profile_time_policy='app-compatible median and missing flag; separate rolling source/app comparison',
        train_calls=0,database_connections=0,production_ai_enabled=False,source_sha256=before,
        limitations=['Exploratory reanalysis of previously inspected samples, not new confirmatory test.',
            'Riiid groups are not TOEIC exams. Held-out rates are noisy performance proxies, not true ability labels.',
            'Same-source new learners are not app validation; shared items create cluster dependence.'])
    (out/'protocol.json').write_text(json.dumps(protocol,indent=2)+'\n',encoding='utf-8')
    saved = joblib.load(ROOT/'models/v2/lightgbm_v2.joblib')
    data = pd.read_csv(ROOT/'data/prepared_v2.csv')
    old = pd.read_csv(ROOT/'data/features_v2.csv')
    if len(data.loc[data.split.eq('train')]) != saved['training_rows']:
        raise ValueError('Artifact training-row provenance mismatch')
    if data.groupby('group_id').split.nunique().gt(1).any():
        raise ValueError('Group split overlap')
    replayed = replay(data,saved['feature_config']).set_index('row_id')
    stored = old.set_index('row_id').loc[replayed.index]
    replay_delta = float(np.abs(replayed[saved['feature_columns']].to_numpy()-stored[saved['feature_columns']].to_numpy()).max())
    if replay_delta > 1e-10:
        raise ValueError('Stored V2 features do not replay')
    train = data.loc[data.split.eq('train')]
    priors = {int(p):(g.answered_correctly.sum()+1)/(len(g)+2) for p,g in train.groupby('part')}
    metadata = pd.read_csv(ROOT/'data/questions.csv')
    raw = pd.read_csv(EXTERNAL/'raw_histories.csv')
    excluded = set(data.user_id)|set(pd.read_csv(ROOT/'data/prepared_sample.csv',usecols=['user_id']).user_id)
    excluded.update(json.loads((ROOT/'data/sample_users_v2.json').read_text())['selected_user_ids'])
    if set(raw.user_id)&excluded or set(raw.row_id)&set(data.row_id):
        raise ValueError('External cohort overlaps training/sample learners or rows')
    manifest = json.loads((EXTERNAL/'manifest.json').read_text())
    if set(raw.user_id)!=set(manifest['selected_user_ids']) or before['models/v2/lightgbm_v2.joblib']!=manifest['model_sha256']['reference_v2']:
        raise ValueError('External cohort/model provenance mismatch')
    external, short = prepare_external(raw,metadata)
    sources = {'external_500':(external,external.evaluate_tail), 'existing_temporal_test':(data,data.split.eq('test'))}
    report = dict(protocol_version=protocol['version'],feature_replay_max_error=replay_delta,external_overlap_users=0,external_overlap_rows=0,
        external_short_exclusions=short,source_data_rows=len(data),training_rows=len(train),sources={},production_ai_enabled=False)
    for name,(source,tail) in sources.items():
        frame = replay(source,saved['feature_config'])
        # merge/sort in replay preserves source row order; assert by row identity, not position assumption.
        mask = frame.row_id.isin(set(source.loc[tail,'row_id']))
        rolling, probabilities = rolling_audit(saved,frame,mask,priors)
        reference = pd.read_csv(EXTERNAL/'predictions.csv' if name=='external_500' else ROOT/'reports/v2/lightgbm_test_predictions.csv')
        column = 'reference_v2' if name=='external_500' else 'predicted_probability'
        check = reference.set_index('row_id').loc[frame.loc[mask,'row_id'],column].to_numpy()
        difference = float(np.abs(probabilities['source_time']-check).max())
        if difference > 1e-10:
            raise ValueError('Historical prediction replay mismatch')
        profiles = freeze_profiles(frame,mask,saved['feature_config'],priors)
        profiles['v2'] = predict(saved,profiles)
        profiles.to_json(private/(name+'_profiles.json'),orient='records',indent=2)
        results = []
        for n in SAMPLE_SIZES:
            result, records = rank_audit(profiles,n)
            results.append(result)
            pd.DataFrame(records).to_csv(private/(name+f'_learner_metrics_n{n}.csv'),index=False)
        report['sources'][name] = dict(users=int(frame.user_id.nunique()),rows=len(frame),rolling=rolling,
            historical_prediction_max_error=difference,ranking=results)
        print(f'{name}: {len(frame):,} rows; rolling and ranking evaluated',flush=True)
    after = {f.relative_to(ROOT).as_posix():sha(f) for f in files}
    if before != after:
        raise RuntimeError('Source/artifact/evaluator changed during audit')
    report['preservation_verified'] = True
    (out/'report.json').write_text(json.dumps(report,indent=2,allow_nan=False)+'\n',encoding='utf-8')
    (out/'manifest.json').write_text(json.dumps(dict(read_only=True,training_calls=0,database_connections=0,
        source_sha256=after,report_sha256=sha(out/'report.json'),python=platform.python_version(),
        private_outputs=str(private.relative_to(ROOT.parent)),production_ai_enabled=False),indent=2)+'\n',encoding='utf-8')
    lines=['# Kiểm định Riiid LightGBM V2 theo Part','',
        'Không train lại, không kết nối database. Đây là phân tích thăm dò trên dữ liệu nguồn đã từng xem kết quả; chưa bật AI cho người học.',
        '', '## Xác suất đúng trên phần dữ liệu giữ lại', '',
        '| Cohort | Cách tính | Nhãn | Log loss | Brier | AUC |','|---|---|---:|---:|---:|---:|']
    for name, source in report['sources'].items():
        for method, result in source['rolling']['methods'].items():
            m=result['overall'];lines.append(f"| {name} | {method} | {m['rows']} | {m['log_loss']:.6f} | {m['brier_score']:.6f} | {m['roc_auc']:.6f} |")
    lines+=['','## Thứ hạng Part với hồ sơ đóng băng','',
        'Primary: ít nhất 10 câu lịch sử riêng biệt và đúng 10 câu mới giữ lại mỗi Part. Chỉ so các Part đủ điều kiện; hồ sơ đủ bảy Part được báo riêng.',
        '', '| Cohort | Phạm vi | Người | Loss V2 | Loss Laplace | Delta V2–Laplace và CI 95% |', '|---|---|---:|---:|---:|---|']
    for name,s in report['sources'].items():
        r=next(r for r in s['ranking'] if r['history_minimum_distinct']==10)
        for scope,c in r['cohorts'].items():
            lines.append(f"| {name} | {scope} | {c['learners']} | {c['methods']['v2']['macro_pairwise_loss']} | {c['methods']['laplace']['macro_pairwise_loss']} | {c['paired_comparisons']['laplace']} |")
    lines+=['','## Giới hạn diễn giải','',
        '- Loss thấp hơn tốt hơn. Thứ hạng là thứ tự hiệu suất trên mini-sample câu giữ lại, không phải nhãn năng lực chuẩn.',
        '- Riiid đã đủ dữ liệu để kiểm tra phương pháp trước khi tuyển người mới, nhưng không chứng minh chuyển sang ngân hàng app.',
        '- Không chuẩn hóa độ khó giữa Part; thời gian chờ đến đủ câu mục tiêu thay đổi theo người. Không gọi đây là phép đo năng lực hiện tại đã xác nhận.',
        '- Bootstrap theo người không loại hết phụ thuộc câu/bundle dùng chung. Hồ sơ đủ bảy Part ít thì kết luận bảy Part phải hạn chế.',
        '- Sensitivity 5/20 câu, metric từng Part, calibration và priority regret nằm trong report.json. Không chọn cấu hình tốt nhất rồi gọi đó là kiểm định xác nhận.',
        '- Gate đồng thuận chỉ giúp từ chối kết luận; các cặp được giữ trùng hướng thống kê lịch sử, không tự chứng minh AI tạo gợi ý tốt hơn.',
        '- Giữ nguyên V2/V3, dataset, evaluator và báo cáo cũ; hash trước/sau khớp.']
    (out/'SUMMARY.md').write_text('\n'.join(lines)+'\n',encoding='utf-8')
    print('OUTPUT='+str(out),flush=True)


if __name__=='__main__':
    main()
