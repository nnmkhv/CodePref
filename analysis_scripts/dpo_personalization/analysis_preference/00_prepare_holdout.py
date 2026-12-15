## Anna Mokhova
from __future__ import annotations
import csv
import hashlib
import json
from collections import Counter, defaultdict
from pathlib import Path
import sys

ROOT = Path('.')
sys.path.insert(0, str(ROOT / 'scripts'))
from common import pair_id, read_jsonl, split_for_pair
OUT = ROOT / 'output' / 'analysis_preference'
DATA = ROOT / 'output' / 'data'
INPUT = ROOT / 'src'


def dump_jsonl(path, records):
    with path.open('w', encoding='utf-8', newline='\n') as f:
        for rec in records:
            f.write(json.dumps(rec, ensure_ascii=False) + '\n')


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    styles = ('pragmatic', 'efficient')
    val_records = {s: list(read_jsonl(DATA / s / 'soft_val.jsonl')) for s in styles}
    train_records = {s: list(read_jsonl(DATA / s / 'soft_train.jsonl')) for s in styles}
    combined = {}
    for style in styles:
        for r in val_records[style]:
            k = (r['pair_id'], r['axis'])
            assert r['split'] == 'val'
            assert split_for_pair(r['pair_id'], seed=42, dev_fraction=.10) == 'val'
            assert r['pair_id'] == pair_id(r['code_a'], r['code_b'])
            if k in combined:
                assert (combined[k]['code_a'], combined[k]['code_b']) == (r['code_a'], r['code_b']), \
                    'Mismatched A/B orientation between cluster validation records'
            else:
                combined[k] = {'pair_id': r['pair_id'], 'axis': r['axis'],
                               'code_a': r['code_a'], 'code_b': r['code_b'], 'split': 'val'}
    train_ids = {r['pair_id'] for ss in train_records.values() for r in ss}
    val_ids = {r['pair_id'] for r in combined.values()}
    if train_ids & val_ids:
        raise RuntimeError('TRAIN/VAL LEAKAGE: at least one pair_id occurs in both')
    combined = dict(sorted(combined.items(), key=lambda kv: (kv[0][1], kv[0][0])))
    if not combined:
        raise RuntimeError('No validation pairs')

    with (INPUT / 'annotator_cluster_membership.csv').open(encoding='utf-8-sig', newline='') as f:
        annotator_cluster = {r['annotator_id']: r['cluster'] for r in csv.DictReader(f)}
    if len(annotator_cluster) != 73:
        raise RuntimeError(f'Unexpected annotator count {len(annotator_cluster)}')

    ratings = []
    matched_rows = 0
    with (INPUT / 'combined_annotation_am_filtered.csv').open(encoding='utf-8-sig', newline='') as f:
        for i, row in enumerate(csv.DictReader(f)):
            axis = row['Preference_type'].strip().lower()
            gid = pair_id(row['Code_A'], row['Code_B'])
            k = (gid, axis)
            if k not in combined:
                continue
            original = combined[k]
            if (row['Code_A'], row['Code_B']) != (original['code_a'], original['code_b']):
                raise RuntimeError(f'A/B code order differs for validation pair {gid}; cannot reuse labels')
            matched_rows += 1
            for slot in ('1st', '2nd', '3rd'):
                annotator = row[f'Annotator_ID_{slot}']
                rating = int(row[f'Annotator_Selected_{slot}'])
                assert annotator in annotator_cluster and 0 <= rating <= 5
                c = annotator_cluster[annotator]
                ratings.append({'pair_id': gid, 'axis': 'efficiency' if axis == 'complexity' else axis,
                                'annotator_id': annotator, 'cluster': 'A' if c == 'Cluster 1' else 'B',
                                'likert': rating, 'score': (rating - 2.5) / 2.5,
                                'source_row_index': i})
    if len(ratings) == 0:
        raise RuntimeError('No heldout human annotations found: check CSV source')

    ann_keys = {(r['pair_id'], 'complexity' if r['axis']=='efficiency' else r['axis']) for r in ratings}
    assert ann_keys == set(combined), (len(ann_keys),len(combined))
    dump_jsonl(OUT / 'heldout_pairs.jsonl', combined.values())
    with (OUT / 'human_ratings_validation.csv').open('w', newline='', encoding='utf-8') as f:
        w = csv.DictWriter(f, fieldnames=['pair_id','axis','annotator_id','cluster','likert','score','source_row_index'])
        w.writeheader(); w.writerows(ratings)
    hist = Counter((r['cluster'], r['axis']) for r in ratings)
    info = {
        'split': 'original 10% pair-group validation, SHA256 seed=42',
        'validation_used_for_checkpoint_selection': True,
        'not_independent_test_set': True,
        'validation_records_pragmatic': len(val_records['pragmatic']),
        'validation_records_efficient': len(val_records['efficient']),
        'shared_validation_pair_ids': len({r['pair_id'] for r in val_records['pragmatic']} &
                                          {r['pair_id'] for r in val_records['efficient']}),
        'heldout_unique_pair_axis_records': len(combined),
        'heldout_human_rating_events': len(ratings),
        'heldout_source_csv_rows': matched_rows,
        'per_cluster_axis_events': {f'{c}/{a}':int(n) for (c,a),n in sorted(hist.items())},
        'fingerprint_sha256': hashlib.sha256((OUT/'heldout_pairs.jsonl').read_bytes()).hexdigest()
    }
    (OUT / 'validation_manifest.json').write_text(json.dumps(info, indent=2), encoding='utf-8')
    print(json.dumps(info, indent=2))
    print('PASS: original validation split reconstructed; no overlap with either training split')

if __name__ == '__main__':
    main()
