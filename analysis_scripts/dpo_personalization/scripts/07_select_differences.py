## Anna Mokhova
from __future__ import annotations
import argparse
import ast
import csv
import difflib
import re
from common import OUTPUTS,read_jsonl


def normalize(src):
    return re.sub(r'\s+',' ',src.strip())


def main(args):
    path=OUTPUTS/'novel_comparison'/'code_generations.jsonl'
    entries=[]
    for rec in read_jsonl(path):
        a=rec['pragmatic_code'];b=rec['efficient_code']
        try:ast.parse(a);ast.parse(b);parseable=True
        except SyntaxError:parseable=False
        similarity=difflib.SequenceMatcher(None,normalize(a),normalize(b)).ratio()
        entries.append({**rec,'similarity':similarity,'distance':1-similarity,'parseable':parseable})
    entries.sort(key=lambda r:r['distance'],reverse=True)
    dest=OUTPUTS/'novel_comparison'
    with (dest/'all_differences.csv').open('w',newline='',encoding='utf-8') as f:
        writer=csv.DictWriter(f,fieldnames=['id','title','distance','similarity','parseable'])
        writer.writeheader();writer.writerows([{k:r[k] for k in writer.fieldnames} for r in entries])
    eligible=[r for r in entries if r['parseable'] and r['distance']>=args.min_distance]
    chosen=eligible[:args.number]
    lines=['# Cluster model generation comparison','',
           f'Candidates: {len(entries)}. Parseable, distance >= {args.min_distance}: {len(eligible)}.',
           'Similarity = difflib normalized source text similarity. This is exploratory, not correctness evaluation.','']
    if len(chosen)<args.number:
        lines+=['**INSUFFICIENT qualified examples: the required five noticeably different examples were not demonstrated.**','']
    for i,r in enumerate(chosen,1):
        lines.extend([f'## {i}. {r["title"]} ({r["id"]})', f'String distance: {r["distance"]:.3f}',
                      '**Problem:**',r['prompt'],'','**Pragmatic engineer:**','```python',r['pragmatic_code'],'```',
                      '**Efficient engineer:**','```python',r['efficient_code'],'```',''])
    (dest/'five_selected_examples.md').write_text('\n'.join(lines),encoding='utf-8')
    print('Qualified examples:',len(eligible),'selected:',len(chosen),'of required:',args.number)
    print('SAVED',dest/'five_selected_examples.md')

if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('--number',type=int,default=5)
    p.add_argument('--min-distance',type=float,default=.20)
    main(p.parse_args())
