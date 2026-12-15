## Anna Mokhova
from __future__ import annotations
import argparse
import csv
import gc
import json
import re
import sys
from pathlib import Path

HERE = Path('followup_eval/scripts')
ROOT = Path('.')
sys.path.insert(0,str(ROOT/'scripts'))
from common import load_model,generation_text
from new_tasks import TASKS
from structural_compare import score_pair

DEST=ROOT/'output'/'followup_eval'/'novel'
STYLES=('pragmatic','efficient')

def norm(s):return re.sub(r'\s+',' ',str(s).strip().casefold())

def verify_new_pool():
    csvpath=ROOT/'src'/'CodePref_filtered.csv'
    if not csvpath.is_file():raise FileNotFoundError(csvpath)
    with csvpath.open(encoding='utf-8-sig',newline='') as f:
        rows=list(csv.DictReader(f))
    if not rows or not {'Problem_title','Problem_description'}<=set(rows[0]):
        raise ValueError('Expected the new filtered CodePref input with Problem_title and Problem_description')
    titles={norm(r['Problem_title']) for r in rows}
    descriptions={norm(r['Problem_description']) for r in rows}
    for t in TASKS:
        if norm(t['title']) in titles or norm(t['prompt']) in descriptions:
            raise ValueError(f'Exact filtered-dataset overlap found: {t["id"]}')
    old=ROOT/'scripts'/'novel_tasks.py'
    if old.exists():
        import importlib.util
        spec=importlib.util.spec_from_file_location('old_novel_tasks',old)
        mod=importlib.util.module_from_spec(spec);spec.loader.exec_module(mod)
        oldtitles={norm(t['title']) for t in mod.TASKS}
        oldprompts={norm(t['prompt']) for t in mod.TASKS}
        for t in TASKS:
            if norm(t['title']) in oldtitles or norm(t['prompt']) in oldprompts:
                raise ValueError(f'Duplicate of the original novel task pool: {t["id"]}')
    print(f'Preflight passed: {len(TASKS)} predeclared tasks vs {len(rows)} filtered CodePref records; exact-title and prompt checks clear.')
    print('IMPORTANT: automatic text screening cannot prove absence of semantic or benchmark-data overlap.')

def read_records(path):
    if not path.exists():return {}
    out={}
    with path.open(encoding='utf-8') as f:
        for line in f:
            if not line.strip():continue
            r=json.loads(line)
            if r['id'] in out:raise ValueError(f'Duplicate generated task ID {r["id"]} in {path}')
            out[r['id']]=r
    return out

def append(path,obj):
    path.parent.mkdir(parents=True,exist_ok=True)
    with path.open('a',encoding='utf-8') as f:
        f.write(json.dumps(obj,ensure_ascii=False)+'\n');f.flush()

def strip_fences(text):
    text=text.strip()
    match=re.search(r'```(?:python|py)?\s*\n(.*?)\n```',text,flags=re.I|re.S)
    if match:return match.group(1).strip()
    return re.sub(r'^```(?:python|py)?\s*\n?','',re.sub(r'\n?```\s*$','',text)).strip()

def generate(style,t,tokenizer,model,max_tokens):
    system='You are a professional Python engineer. Return only Python source code; no discussion, prose, or Markdown fences.'
    text=generation_text(tokenizer,model,[{'role':'system','content':system},
      {'role':'user','content':t['prompt']+'\n\nReturn a complete function definition with the required name and signature. Include any necessary standard-library imports.'}],max_tokens)
    return strip_fences(text)

def report(ef_records,p_records,target,final=False):
    items=[]; chosen=[]; selected_domains=set()
    for t in TASKS:
        if t['id'] not in ef_records:continue
        p=p_records[t['id']]; e=ef_records[t['id']]
        scored=score_pair(p['code'],e['code'],t['entry_point'])
        keep=bool(scored['qualified'] and t['domain'] not in selected_domains and len(chosen)<target)
        if keep:chosen.append(t['id']);selected_domains.add(t['domain'])
        items.append({**t,**scored,'selected':keep,'pragmatic_code':p['code'],'efficient_code':e['code']})
    DEST.mkdir(parents=True,exist_ok=True)
    with (DEST/'paired_attempts.jsonl').open('w',encoding='utf-8') as f:
        for rec in items:f.write(json.dumps(rec,ensure_ascii=False)+'\n')
    import csv as _csv
    with (DEST/'all_pair_scores.csv').open('w',newline='',encoding='utf-8') as f:
        w=_csv.DictWriter(f,fieldnames=['id','domain','title','valid','source_distance','ast_shape_distance','qualified','selected','feature_changes'])
        w.writeheader()
        for rec in items:w.writerow({k:json.dumps(rec[k]) if k=='feature_changes' else rec.get(k) for k in w.fieldnames})
    lines=['# Five structurally different candidate solution pairs','',
           f'Predeclared pool: {len(TASKS)} tasks. Paired attempts: {len(items)}. Selected: {len(chosen)}/{target}.','',
           '**Interpretation:** Static AST-structural screening only; syntactic validity is checked, **not** functional correctness. Human review of meaningfulness and independent tests are required.','',
           'Source-code token distance and AST shape distance both ignore comments/whitespace; selected pairs also differ on concrete AST features or algorithm-related calls.','']
    if len(chosen)<target:lines+=['**The threshold was not reached within the predeclared pool. Do not report five representative examples.**','']
    for i,rec in enumerate((r for r in items if r['selected']),1):
        lines.extend([f'## {i}. {rec["title"]} ({rec["id"]}, {rec["domain"]})','',
                     f'Source token distance: {rec["source_distance"]}; AST shape distance: {rec["ast_shape_distance"]}.','',
                     '**Structural differences:** '+', '.join(rec['feature_changes']), '',
                     '**Problem:**',rec['prompt'],'','**Pragmatic:**','```python',rec['pragmatic_code'],'```','',
                     '**Efficient:**','```python',rec['efficient_code'],'```',''])
    (DEST/'five_selected_examples_extended.md').write_text('\n'.join(lines)+'\n',encoding='utf-8')
    (DEST/'selection_manifest.json').write_text(json.dumps({'pool_size':len(TASKS),'paired_attempts':len(items),'target':target,
        'selected_ids':chosen,'selected_domains':sorted(selected_domains),'selection_method':'source_token_distance >= 0.30 and AST shape >= 0.15 and different structural features, plus distinct task domains; syntactic validity only',
        'completed':len(chosen)>=target,'exhausted':len(ef_records)>=len(TASKS)},indent=2)+'\n',encoding='utf-8')
    return len(chosen)

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--phase',choices=STYLES,required=True)
    ap.add_argument('--max-new-tokens',type=int,default=768)
    ap.add_argument('--target',type=int,default=5)
    ap.add_argument('--limit',type=int,default=0,help='Smoke only. 0 = all 40 tasks; output stays in smoke-specific files with --smoke')
    ap.add_argument('--smoke',action='store_true')
    args=ap.parse_args()
    if args.target<1 or args.target>7:ap.error('--target must be in 1..7 (one per domain)')
    if args.limit and not args.smoke:ap.error('--limit is only permitted with --smoke to protect full results')
    verify_new_pool()
    DEST.mkdir(parents=True,exist_ok=True)
    prefix='smoke_' if args.smoke else ''
    path=DEST/f'{prefix}{args.phase}.jsonl'
    existing=read_records(path)
    tasks=TASKS[:args.limit] if args.limit else TASKS
    if args.phase=='efficient':
        source=DEST/f'{prefix}pragmatic.jsonl'
        pragmatic=read_records(source)
        if set(t['id'] for t in tasks)-set(pragmatic):
            raise ValueError(f'Pragmatic generation is missing tasks; complete {source} before efficient phase')
        if not args.smoke and report(existing,pragmatic,args.target)>=args.target:
            print('Target already reached; no further GPU generation required.');return
    adapter=ROOT/'output'/args.phase/'dpo_rationales'/'final_adapter'
    if not (adapter/'adapter_config.json').exists():raise FileNotFoundError(adapter)
    print('Loading',args.phase,'DPO adapter',adapter,flush=True)
    tok,model=load_model(adapter=adapter)
    try:
        for i,t in enumerate(tasks,1):
            if t['id'] in existing:
                print(f'{args.phase} {i}/{len(tasks)} {t["id"]}: already present',flush=True)
            else:
                code=generate(args.phase,t,tok,model,args.max_new_tokens)
                entry={**t,'code':code,'max_new_tokens':args.max_new_tokens}
                append(path,entry);existing[t['id']]=entry
                print(f'{args.phase} {i}/{len(tasks)} {t["id"]}: generated {len(code)} chars',flush=True)
            if args.phase=='efficient' and not args.smoke:
                selected=report(existing,pragmatic,args.target)
                print(f'After {len(existing)} paired tasks: selected {selected}/{args.target}',flush=True)
                if selected>=args.target:break
    finally:
        del model;gc.collect()
        try:
            import torch
            torch.cuda.empty_cache()
        except ImportError:pass
    if args.phase=='efficient':
        if args.smoke:
            print('Smoke produced candidate pairs. Full selection outputs were not modified.')
        else:
            selected=report(existing,pragmatic,args.target,True)
            if selected<args.target:raise SystemExit(f'INCOMPLETE: only {selected}/{args.target} pairs met structural criteria. Full audit retained; review manually or preregister another task pool.')
            print(f'SUCCESS: {selected} structurally different pairs selected across distinct domains.')

if __name__=='__main__':main()
