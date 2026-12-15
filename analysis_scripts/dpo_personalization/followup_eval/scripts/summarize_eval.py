## Anna Mokhova
from __future__ import annotations
import csv
import json
from math import comb
from pathlib import Path

ROOT = Path('.')
DIR=ROOT/'output'/'followup_eval'/'humaneval'
STYLES=('pragmatic','efficient')

def results_path(style):
    a=DIR/f'{style}_eval_results.json'
    b=DIR/f'{style}.eval_results.json'
    paths=[x for x in (a,b) if x.exists()]
    if len(paths)!=1:raise FileNotFoundError(f'Exactly one EvalPlus result expected for {style}; found {paths}')
    return paths[0]

def passes(style):
    path=results_path(style)
    obj=json.loads(path.read_text(encoding='utf-8'))
    if 'eval' not in obj or not isinstance(obj['eval'],dict):raise ValueError(f'{path}: missing eval dict')
    taskmap=obj['eval']
    expected={f'HumanEval/{i}' for i in range(164)}
    if set(taskmap)!=expected:raise ValueError(f'{path}: incomplete task coverage {len(taskmap)}/164')
    base={}; plus={}
    for task,entries in taskmap.items():
        if len(entries)!=1:raise ValueError(f'{path}, {task}: expected one completion, got {len(entries)}')
        entry=entries[0]
        if 'base_status' not in entry or 'plus_status' not in entry:
            raise ValueError(f'{path} {task}: missing base_status / plus_status; did evaluation run without --base-only?')
        if entry['plus_status'] is None:raise ValueError(f'{path} {task}: plus_status is null')
        base[task]=entry['base_status']=='pass'
        plus[task]=(entry['base_status']=='pass' and entry['plus_status']=='pass')
    return base,plus,obj.get('hash'),str(path)

def exact_mcnemar(n10,n01):
    n=n10+n01
    if not n:return 1.0
    return min(1.0,2*sum(comb(n,k) for k in range(min(n10,n01)+1))/2**n)

def main():
    metrics={}; rows=[]; passes_by_style={}
    styles = (*STYLES, 'base') if any((DIR / name).exists() for name in ('base_eval_results.json', 'base.eval_results.json')) else STYLES
    for style in styles:
        he,hep,h,path=passes(style)
        passes_by_style[style]=(he,hep)
        metrics[style]={'HumanEval_pass@1':sum(he.values())/164,'HumanEval+_pass@1':sum(hep.values())/164,'HumanEval_correct':sum(he.values()),'HumanEval+_correct':sum(hep.values()),'evalplus_dataset_hash':h,'result_path':path}
        rows.append({'model':style,**metrics[style]})
    hashes={r['evalplus_dataset_hash'] for r in rows}
    if len(hashes)!=1:raise ValueError(f'EvalPlus dataset hashes differ between models: {hashes}')
    comparison=[]
    for name,index in (('HumanEval',0),('HumanEval+',1)):
        p=passes_by_style['pragmatic'][index];e=passes_by_style['efficient'][index]
        p_only=sum(p[t] and not e[t] for t in p)
        e_only=sum(e[t] and not p[t] for t in p)
        comparison.append({'benchmark':name,'pragmatic_only_pass':p_only,'efficient_only_pass':e_only,'both_pass':sum(p[t] and e[t] for t in p),'both_fail':sum(not p[t] and not e[t] for t in p),'mcnemar_exact_two_sided_p':exact_mcnemar(p_only,e_only)})
    csv_path=DIR/'pass_at_1_summary.csv'
    with csv_path.open('w',newline='',encoding='utf-8') as f:
        w=csv.DictWriter(f,fieldnames=list(rows[0]));w.writeheader();w.writerows(rows)
    with (DIR / 'TABLE_5.csv').open('w', newline='', encoding='utf-8') as f:
        writer = csv.writer(f)
        writer.writerow(['Model', 'HumanEval_pass@1_percent', 'HumanEval+_pass@1_percent'])
        for style in ('base', 'efficient', 'pragmatic'):
            m = metrics.get(style)
            writer.writerow([style, round(100 * m['HumanEval_pass@1'], 2) if m else 'NA',
                             round(100 * m['HumanEval+_pass@1'], 2) if m else 'NA'])
    with (DIR/'paired_comparison.csv').open('w',newline='',encoding='utf-8') as f:
        w=csv.DictWriter(f,fieldnames=list(comparison[0]));w.writeheader();w.writerows(comparison)
    lines=['# HumanEval and HumanEval+ — cluster DPO adapters','',f'EvalPlus dataset hash: `{next(iter(hashes))}`','',
           '| Model | HumanEval pass@1 | HumanEval+ pass@1 |', '|---|---:|---:|']
    for style in styles:
        m=metrics[style];lines.append(f'| {style} | {100*m["HumanEval_pass@1"]:.2f}% ({m["HumanEval_correct"]}/164) | {100*m["HumanEval+_pass@1"]:.2f}% ({m["HumanEval+_correct"]}/164) |')
    lines.extend(['','## Paired task-level comparisons','', '| Benchmark | Pragmatic only | Efficient only | Exact two-sided McNemar p |','|---|---:|---:|---:|'])
    for r in comparison:lines.append(f'| {r["benchmark"]} | {r["pragmatic_only_pass"]} | {r["efficient_only_pass"]} | {r["mcnemar_exact_two_sided_p"]:.4g} |')
    lines.extend(['','Both HumanEval and HumanEval+ scores are based on the **same** one-shot solution per task. HumanEval+ requires passing both base and additional tests.',
                  'The paired exact test is exploratory; it does not adjust for multiple comparisons.',''])
    (DIR/'pass_at_1_summary.md').write_text('\n'.join(lines),encoding='utf-8')
    print('\n'.join(lines))

if __name__=='__main__':main()
