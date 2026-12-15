## Anna Mokhova
from __future__ import annotations
import argparse
from collections import Counter, defaultdict
from common import INPUTS, DATA, CLUSTERS, AXES, clean, rows, pair_id, split_for_pair, write_jsonl
import json


def prepare(seed=42, val_fraction=.10):
    annotators = {x['annotator_id']:x['cluster'] for x in rows(INPUTS/'annotator_cluster_membership.csv')}
    grouped = defaultdict(lambda: {'rating_counts': [0]*6})
    rationales = defaultdict(list)
    counts = Counter()
    for row in rows(INPUTS/'combined_annotation_am_filtered.csv'):
        axis = row['Preference_type'].lower().strip()
        assert axis in AXES
        a, b = row['Code_A'], row['Code_B']
        gid = pair_id(a,b)
        # Keep the preference axis in the training key; share pair_id across dimensions for split.
        for slot in ('1st','2nd','3rd'):
            person = row[f'Annotator_ID_{slot}']
            if person not in annotators: raise ValueError(f'Unknown annotator {person}')
            cluster_name = annotators[person]
            style = next(k for k,v in CLUSTERS.items() if v == cluster_name)
            key = (style,gid,axis,a,b)
            r = clean(row[f'Annotator_Selected_{slot}'])
            if r not in {'0','1','2','3','4','5'}:
                raise ValueError(f'Unexpected preference rating {r!r}')
            score = int(r)
            group = grouped[key]
            group['rating_counts'][score] += 1
            counts[style] += 1
            human_text = clean(row[f'FreeText_Ann_{slot}'])
            if human_text:
                rationales[style].append({'pair_id':gid,'axis':axis,'code_a':a,'code_b':b,
                                          'score':score,'human_rationale':human_text,
                                          'annotator_id':person,'split':split_for_pair(gid,seed,val_fraction)})
    output = {'seed':seed,'val_fraction':val_fraction,'cluster_map':CLUSTERS, 'style':{}}
    for style in CLUSTERS:
        records = []
        for (group_style,gid,axis,a,b),group in grouped.items():
            if group_style != style: continue
            hist = group['rating_counts']
            n = sum(hist)
            records.append({'pair_id':gid,'axis':axis,'code_a':a,'code_b':b,'count':n,
                            'counts':hist,'soft_labels':[v/n for v in hist],
                            'split':split_for_pair(gid,seed,val_fraction)})
        r_records = rationales[style]
        for split in ('train','val'):
            write_jsonl(DATA/style/f'soft_{split}.jsonl', (r for r in records if r['split']==split))
            write_jsonl(DATA/style/f'rationale_candidates_{split}.jsonl',
                        (r for r in r_records if r['split']==split))
        output['style'][style] = {
            'numeric_rating_events':counts[style],
            'soft_pair_axis_records':len(records),
            'soft_train':sum(r['split']=='train' for r in records),
            'soft_val':sum(r['split']=='val' for r in records),
            'human_rationale_events':len(r_records),
            'rationale_train':sum(r['split']=='train' for r in r_records),
            'rationale_val':sum(r['split']=='val' for r in r_records)}
    seen={}
    for (style,gid,axis,a,b) in grouped:
        split = split_for_pair(gid,seed,val_fraction)
        if gid in seen and seen[gid] != split: raise AssertionError('Leakage across split')
        seen[gid]=split
    DATA.mkdir(parents=True,exist_ok=True)
    (DATA/'split_summary.json').write_text(json.dumps(output,indent=2),encoding='utf-8')
    print(json.dumps(output,indent=2))
    return output

if __name__ == '__main__':
    p=argparse.ArgumentParser()
    p.add_argument('--seed',type=int,default=42)
    p.add_argument('--val-fraction',type=float,default=.10)
    a=p.parse_args()
    if not 0 < a.val_fraction < .5: p.error('val fraction must lie between 0 and .5')
    prepare(a.seed,a.val_fraction)
