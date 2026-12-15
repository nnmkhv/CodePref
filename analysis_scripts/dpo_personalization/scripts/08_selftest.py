## Anna Mokhova
from __future__ import annotations
import json
from collections import Counter
from common import ROOT,INPUTS,DATA,CLUSTERS,rows,read_jsonl,pair_id,split_for_pair,clean


def main():
    summary=json.loads((DATA/'split_summary.json').read_text(encoding='utf-8'))
    assert summary['style']['pragmatic']['numeric_rating_events']==4674
    assert summary['style']['efficient']['numeric_rating_events']==2634
    assert summary['style']['pragmatic']['human_rationale_events']==300
    assert summary['style']['efficient']['human_rationale_events']==113
    assignments={}
    for cluster in CLUSTERS:
        for split in ('train','val'):
            for r in read_jsonl(DATA/cluster/f'soft_{split}.jsonl'):
                assert r['axis'] in {'commenting','complexity','modularity'}
                assert len(r['counts'])==6 and sum(r['counts'])==r['count']
                assert abs(sum(r['soft_labels'])-1)<1e-8
                assert r['pair_id']==pair_id(r['code_a'],r['code_b'])
                if r['pair_id'] in assignments:
                    assert assignments[r['pair_id']]==split, 'Train/val leakage across styles'
                assignments[r['pair_id']]=split
            for r in read_jsonl(DATA/cluster/f'rationale_candidates_{split}.jsonl'):
                assert r['human_rationale'] and clean(r['human_rationale'])
                assert r['axis'] in {'commenting','complexity','modularity'}
                assert assignments[r['pair_id']]==split
    assert len(assignments)>1000
    print('PASS: 6-bin probabilities, no readability axis, valid chosen rationales, global pair split.')
    print('PASS: 4,674/2,634 numeric labels and 300/113 human rationales checked.')

if __name__=='__main__':main()
