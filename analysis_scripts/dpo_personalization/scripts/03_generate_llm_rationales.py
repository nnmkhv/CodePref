## Anna Mokhova
from __future__ import annotations
import argparse
import json
from common import CLUSTERS,DATA,read_jsonl,write_jsonl,rationale_messages,load_model,generation_text,truncate_code_pair


def main(args):
    candidates=[]
    for split in ('train','val'):
        candidates.extend(read_jsonl(DATA/args.cluster/f'rationale_candidates_{split}.jsonl'))
    if not candidates: raise RuntimeError('No human rationales found. Run prep first.')
    tokenizer,model=load_model()
    output=[]
    for index, rec in enumerate(candidates):
        limited=truncate_code_pair(rec,tokenizer,args.max_prompt_tokens)
        prompt=rationale_messages(limited)
        generated=generation_text(tokenizer,model,prompt,args.max_new_tokens)
        if not generated or generated.casefold().strip()==rec['human_rationale'].casefold().strip():
            raise RuntimeError(f'Missing/identical LLM rationale at row {index}; refusing invalid DPO pair')
        output.append({k:rec[k] for k in ['pair_id','axis','code_a','code_b','score','split','annotator_id']}
                      |{'prompt':prompt,'chosen':rec['human_rationale'],
                        'rejected':generated,'negative_model':'base_qwen3_coder_30b'})
        if (index+1)%25==0:print('Generated',index+1,'/',len(candidates),flush=True)
    for split in ('train','val'):
        records=[r for r in output if r['split']==split]
        write_jsonl(DATA/args.cluster/f'dpo_{split}.jsonl',records)
        print(args.cluster,split,'DPO pairs',len(records),flush=True)
    (DATA/args.cluster/'rationale_generation_manifest.json').write_text(
        json.dumps({'cluster':args.cluster,'generated_pairs':len(output),
        'negative_model':'base_qwen3_coder_30b','policy':'No human chosen rationale passed to generator.'},indent=2),encoding='utf-8')

if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('--cluster',choices=CLUSTERS,required=True)
    p.add_argument('--max-new-tokens',type=int,default=160)
    p.add_argument('--max-prompt-tokens',type=int,default=1600)
    main(p.parse_args())
