## Anna Mokhova
from __future__ import annotations
import argparse
import ast
import hashlib
import json
import shutil
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path('.')
FOLLOWUP = ROOT / 'output' / 'followup_eval'
EXPECTED = {f'HumanEval/{i}' for i in range(164)}
STYLES = ('pragmatic', 'efficient')

def read_rows(path):
    result=[]
    with path.open(encoding='utf-8') as f:
        for lineno, line in enumerate(f,1):
            if line.strip():
                obj=json.loads(line)
                if not isinstance(obj,dict):
                    raise ValueError(f'{path}:{lineno}: not an object')
                result.append(obj)
    return result

def sha256(path):
    s=hashlib.sha256()
    with path.open('rb') as f:
        for blob in iter(lambda:f.read(1<<20),b''):
            s.update(blob)
    return s.hexdigest()

def validate(path):
    rows=read_rows(path)
    ids=[r.get('task_id') for r in rows]
    dup=sorted(k for k,v in Counter(ids).items() if v>1)
    missing=sorted(EXPECTED-set(ids))
    extra=sorted(set(ids)-EXPECTED)
    if len(rows)!=164 or dup or missing or extra:
        raise ValueError(f'{path}: invalid task coverage: rows={len(rows)} duplicate={dup[:5]} missing={missing[:5]} extra={extra[:5]}')
    nonstrings=[r.get('task_id') for r in rows if not isinstance(r.get('solution'),str)]
    if nonstrings:raise ValueError(f'{path}: solution must be string: {nonstrings[:5]}')
    syntax=[]; empty=[]; names=[]
    for r in rows:
        code=r['solution']
        if not code.strip():empty.append(r['task_id']);continue
        try:ast.parse(code)
        except SyntaxError:syntax.append(r['task_id'])
    return {'rows':len(rows),'unique_task_ids':len(set(ids)),'syntax_invalid':syntax,'empty':empty,'sha256':sha256(path)}

def main():
    p=argparse.ArgumentParser()
    p.add_argument('--force',action='store_true',help='Replace staged files even if they differ')
    args=p.parse_args()
    dest=FOLLOWUP/'humaneval';dest.mkdir(parents=True,exist_ok=True)
    report={'timestamp_utc':datetime.now(timezone.utc).isoformat(),'benchmark':'HumanEval (164 samples), EvalPlus 0.3.1 recommended','models':{}}
    styles = (*STYLES, 'base') if (ROOT / 'output/base/humaneval/samples.jsonl').exists() else STYLES
    for style in styles:
        adapter=ROOT/'output'/style/'dpo_rationales'/'final_adapter'/'adapter_config.json'
        if style != 'base' and not adapter.exists():raise FileNotFoundError(f'Missing DPO adapter: {adapter}')
        src=ROOT/'output'/style/'humaneval'/'samples.jsonl'
        if not src.exists():raise FileNotFoundError(f'Missing original samples: {src}; run existing scripts/05_generate_humaneval.py first')
        meta=validate(src)
        tgt=dest/f'{style}.jsonl'
        if tgt.exists() and sha256(tgt)!=meta['sha256'] and not args.force:
            raise RuntimeError(f'Existing staged file differs: {tgt}; use --force to restage (old eval results must be discarded)')
        if not tgt.exists() or args.force:
            if args.force:
                for result in (dest/f'{style}_eval_results.json',dest/f'{style}.eval_results.json'):
                    if result.exists():raise RuntimeError(f'Refusing to overwrite staged samples while evaluation exists: {result}')
            shutil.copyfile(src,tgt)
        assert sha256(tgt)==meta['sha256']
        report['models'][style]={'adapter':str(adapter.parent) if style != 'base' else None,'source':str(src),'staged':str(tgt),**meta}
        print(f'{style}: 164 distinct tasks; syntax-invalid {len(meta["syntax_invalid"])}; empty {len(meta["empty"])}; SHA256 {meta["sha256"]}')
    (dest/'samples_manifest.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
    print('Staged unchanged copies under',dest)
    print('The solution strings have not been modified or executed.')

if __name__=='__main__':main()
