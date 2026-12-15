## Anna Mokhova
from __future__ import annotations
import argparse
import csv
import json
import os
import sys
from pathlib import Path

ROOT = Path('.')
sys.path.insert(0, str(ROOT / 'scripts'))
from common import MODEL_ID, label_messages, truncate_code_pair, read_jsonl

OUT = ROOT/'output'/'analysis_preference'


def main():
    p = argparse.ArgumentParser()
    p.add_argument('--include-soft', action='store_true', help='also score each soft-only adapter (recommended)')
    p.add_argument('--overwrite', action='store_true')
    p.add_argument('--limit', type=int, default=0, help='dry-run/smoke test count; DO NOT USE for final plots')
    p.add_argument('--max-prompt-tokens', type=int, default=2048)
    args = p.parse_args()

    import torch
    from transformers import AutoTokenizer, AutoModelForCausalLM
    from peft import PeftModel

    if not torch.cuda.is_available():
        raise RuntimeError('CUDA GPU required; submit under slurm/score_preference.sbatch')
    records = list(read_jsonl(OUT/'heldout_pairs.jsonl'))
    if args.limit > 0:
        records = records[:args.limit]
    if not records:
        raise RuntimeError('Run 00_prepare_holdout.py first')

    adapters = {
        'pers_A': ROOT/'output/pragmatic/dpo_rationales/final_adapter',
        'pers_B': ROOT/'output/efficient/dpo_rationales/final_adapter',
    }
    if args.include_soft:
        adapters.update({
            'soft_A': ROOT/'output/pragmatic/soft_labels/best_adapter',
            'soft_B': ROOT/'output/efficient/soft_labels/best_adapter',
        })
    for name, path in adapters.items():
        if not (path/'adapter_config.json').is_file():
            raise FileNotFoundError(f'Missing LoRA adapter: {name} => {path}')

    predictions_path = OUT / ('model_predictions_smoke.csv' if args.limit else 'model_predictions_validation.csv')
    if predictions_path.exists() and not args.overwrite:
        raise FileExistsError(f'{predictions_path} already exists. Use --overwrite only intentionally.')

    print('Loading',MODEL_ID,flush=True)
    tok = AutoTokenizer.from_pretrained(MODEL_ID, trust_remote_code=False)
    if tok.pad_token_id is None:
        tok.pad_token = tok.eos_token
    tok.padding_side = 'left'
    label_tokens = [tok.encode(str(j),add_special_tokens=False) for j in range(6)]
    if any(len(x)!=1 for x in label_tokens) or len({x[0] for x in label_tokens})!=6:
        raise RuntimeError(f'Invalid numeric token labels: {label_tokens}')
    label_ids = torch.tensor([x[0] for x in label_tokens],dtype=torch.long,device='cuda:0')

    base = AutoModelForCausalLM.from_pretrained(
        MODEL_ID, torch_dtype=torch.bfloat16, device_map={'':0}, trust_remote_code=False
    )
    names = list(adapters)
    model = PeftModel.from_pretrained(base, str(adapters[names[0]]),adapter_name=names[0],is_trainable=False)
    for name in names[1:]:
        model.load_adapter(str(adapters[name]),adapter_name=name,is_trainable=False)
    model.eval()

    columns = ['pair_id','axis','model','score','expected_rating']+[f'p{j}' for j in range(6)]
    temp = predictions_path.with_suffix('.partial.csv')
    if temp.exists() and not args.overwrite:
        raise FileExistsError(f'{temp} exists from a previous run; inspect before rerunning with --overwrite')
    completed = 0
    with temp.open('w',newline='',encoding='utf-8') as f:
        writer = csv.DictWriter(f,fieldnames=columns)
        writer.writeheader()
        for i,rec in enumerate(records,1):
            limited=truncate_code_pair(rec,tok,args.max_prompt_tokens)
            prompt=tok.apply_chat_template(label_messages(limited),tokenize=False,add_generation_prompt=True)
            enc=tok(prompt,truncation=True,max_length=args.max_prompt_tokens,return_tensors='pt').to('cuda:0')
            for name in ['vanilla']+names:
                with torch.inference_mode():
                    if name == 'vanilla':
                        with model.disable_adapter():
                            logits = model(input_ids=enc['input_ids'],attention_mask=enc['attention_mask'],use_cache=False).logits
                    else:
                        model.set_adapter(name)
                        logits = model(input_ids=enc['input_ids'],attention_mask=enc['attention_mask'],use_cache=False).logits
                    raw=logits[0,-1,label_ids].float()
                    prob=torch.softmax(raw,dim=-1).cpu().tolist()
                expected=sum(j*prob[j] for j in range(6))
                writer.writerow(dict(pair_id=rec['pair_id'],axis='efficiency' if rec['axis']=='complexity' else rec['axis'],
                                     model=name,score=(expected-2.5)/2.5,expected_rating=expected,
                                     **{f'p{j}':prob[j] for j in range(6)}))
            completed+=1
            if i%20==0 or i==len(records):
                f.flush()
                print(f'Scored {completed}/{len(records)} validation comparisons × {len(names)+1} models',flush=True)
    temp.replace(predictions_path)
    print('SAVED:',predictions_path,flush=True)

if __name__ == '__main__':
    main()
