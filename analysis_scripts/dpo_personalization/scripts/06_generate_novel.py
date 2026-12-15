## Anna Mokhova
from __future__ import annotations
import argparse
import difflib
import json
from common import CLUSTERS,INPUTS,OUTPUTS,rows,load_model,generation_text,write_jsonl
from novel_tasks import TASKS
from  pathlib import Path


def main(args):
    titles={r['Problem_title'].strip().casefold() for r in rows(INPUTS/'CodePref_filtered.csv')}
    descriptions=[r['Problem_description'].strip().casefold() for r in rows(INPUTS/'CodePref_filtered.csv')]
    for task in TASKS:
        if task['title'].casefold() in titles or any(task['prompt'].strip().casefold() == d for d in descriptions):
            raise ValueError(f'Known CodePref overlap for task {task["id"]}')
    output={task['id']:{'id':task['id'],'title':task['title'],'prompt':task['prompt']} for task in TASKS}
    selected=TASKS[:args.limit] if args.limit else TASKS
    for style in CLUSTERS:
        adapter=OUTPUTS/style/'dpo_rationales'/'final_adapter'
        if not (adapter/'adapter_config.json').exists():raise FileNotFoundError(adapter)
        tok,model=load_model(adapter=adapter)
        for i,task in enumerate(selected,1):
            messages=[{'role':'system','content':'You are an experienced Python developer. Return Python source code only, without markdown fences or explanation.'},
                      {'role':'user','content':task['prompt']}]
            text=generation_text(tok,model,messages,args.max_new_tokens)
            text=text.removeprefix('```python').removeprefix('```').strip()
            if text.endswith('```'): text=text[:-3].rstrip()
            output[task['id']][style+'_code']=text
            if i%4==0:print(style,'generated',i,flush=True)
        del model
        import gc,torch
        gc.collect();torch.cuda.empty_cache()
    dest=OUTPUTS/'novel_comparison'
    write_jsonl(dest/'code_generations.jsonl',[output[t['id']] for t in selected])
    print('SAVED',dest/'code_generations.jsonl')

if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('--limit',type=int,default=0,help='Smoke test only; 0 = all 14 tasks')
    p.add_argument('--max-new-tokens',type=int,default=768)
    main(p.parse_args())
