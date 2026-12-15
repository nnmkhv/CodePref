## Anna Mokhova
from __future__ import annotations
import argparse
import ast
import json
import re
from pathlib import Path
from common import CLUSTERS,OUTPUTS,load_model,generation_text,write_jsonl


def strip_fence(text):
    text=text.strip()
    if text.startswith('```'):
        text=re.sub(r'^```(?:python|py)?\s*\n?', '',text,flags=re.I)
        text=re.sub(r'\n?```.*$', '',text,flags=re.S)
    return text.strip()


def generate(cluster,limit=0,max_new_tokens=768):
    from evalplus.data import get_human_eval_plus
    problems=get_human_eval_plus()
    adapter = None if cluster == 'base' else OUTPUTS / cluster / 'dpo_rationales' / 'final_adapter'
    if adapter is not None and not (adapter / 'adapter_config.json').exists():
        raise FileNotFoundError(adapter)
    tokenizer,model=load_model(adapter=adapter)
    results=[]; audits=[]
    for i,(task_id,task) in enumerate(sorted(problems.items()),1):
        if limit and i>limit:break
        messages=[{'role':'system','content':'You are an expert Python programmer. Write valid Python code only. No markdown fences or explanation.'},
                  {'role':'user','content': 'Implement the function specified below. Return the COMPLETE function definition, keeping the name and callable signature. '\
                   'Include necessary standard-library imports if needed.\n\n'+task['prompt']}]
        code=strip_fence(generation_text(tokenizer,model,messages,max_new_tokens))
        valid=False
        try:
            tree=ast.parse(code)
            valid=any(isinstance(n,(ast.FunctionDef,ast.AsyncFunctionDef)) and n.name==task['entry_point'] for n in tree.body)
        except SyntaxError: pass
        results.append({'task_id':task_id,'solution':code})
        audits.append({'task_id':task_id,'parseable_and_correct_entry_point':valid})
        if i%10==0:print(f'{cluster}: {i} HumanEval solutions generated',flush=True)
    dest=OUTPUTS/cluster/'humaneval';dest.mkdir(parents=True,exist_ok=True)
    write_jsonl(dest/'samples.jsonl',results)
    write_jsonl(dest/'generation_audit.jsonl',audits)
    print('SAVED',dest/'samples.jsonl','valid parses',sum(v['parseable_and_correct_entry_point'] for v in audits),'/',len(audits))

if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('--cluster',choices=[*CLUSTERS, 'base'],required=True)
    p.add_argument('--limit',type=int,default=0,help='Only for GPU smoke test. 0 = complete 164 tasks.')
    p.add_argument('--max-new-tokens',type=int,default=768)
    a=p.parse_args();generate(a.cluster,a.limit,a.max_new_tokens)
