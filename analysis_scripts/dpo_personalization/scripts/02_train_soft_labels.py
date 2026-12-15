## Anna Mokhova
from __future__ import annotations
import argparse
import json
from pathlib import Path
import torch
import torch.nn.functional as F
from common import DATA, OUTPUTS, CLUSTERS, label_messages, read_jsonl, load_model, add_lora, seeded, truncate_code_pair


def main(args):
    seeded(args.seed)
    train = list(read_jsonl(DATA/args.cluster/'soft_train.jsonl'))
    val = list(read_jsonl(DATA/args.cluster/'soft_val.jsonl'))
    assert train and val, 'Run scripts/01_prepare_data.py before training.'
    tok, model = load_model(train=True)
    model = add_lora(model)
    model.enable_input_require_grads()
    model.gradient_checkpointing_enable()
    ids = [tok.encode(str(i),add_special_tokens=False) for i in range(6)]
    if any(len(v)!=1 for v in ids) or len(set(v[0] for v in ids))!=6:
        raise RuntimeError(f'Numeric labels are not six distinct one-token outputs: {ids}')
    label_ids = torch.tensor([v[0] for v in ids],device=model.device)
    optimizer = torch.optim.AdamW((p for p in model.parameters() if p.requires_grad), lr=args.learning_rate)
    out = OUTPUTS/args.cluster/'soft_labels'
    out.mkdir(parents=True,exist_ok=True)
    tokenized=[]
    def example(rec):
        limited = truncate_code_pair(rec,tok,args.max_prompt_tokens)
        prompt = tok.apply_chat_template(label_messages(limited), tokenize=False,add_generation_prompt=True)
        enc = tok(prompt, truncation=True,max_length=args.max_prompt_tokens,return_tensors='pt')
        return enc['input_ids'].to(model.device), enc['attention_mask'].to(model.device), \
               torch.tensor(rec['soft_labels'],device=model.device,dtype=torch.float32)
    def loss_for(rec):
        input_ids, attn, target = example(rec)
        logits = model(input_ids=input_ids,attention_mask=attn,use_cache=False).logits[0,-1,label_ids].float()
        return -(target*F.log_softmax(logits,dim=-1)).sum()
    best = float('inf')
    step=0
    for epoch in range(args.epochs):
        import random
        random.shuffle(train)
        optimizer.zero_grad(set_to_none=True)
        total=0.0
        for i,rec in enumerate(train,1):
            loss=loss_for(rec)
            (loss/args.gradient_accumulation).backward()
            total += loss.detach().item()
            if i%args.gradient_accumulation==0 or i==len(train):
                torch.nn.utils.clip_grad_norm_((p for p in model.parameters() if p.requires_grad),1.)
                optimizer.step(); optimizer.zero_grad(set_to_none=True); step+=1
                if step%args.log_every==0:
                    print(f'[{args.cluster}] epoch={epoch+1} step={step} avg_loss={total/i:.4f}',flush=True)
                if args.max_steps>0 and step>=args.max_steps: break
        model.eval()
        with torch.no_grad():
            validation=sum(loss_for(r).item() for r in val)/len(val)
        model.train()
        print(f'[{args.cluster}] epoch={epoch+1} val_soft_CE={validation:.5f}',flush=True)
        if validation < best:
            best = validation
            model.save_pretrained(str(out/'best_adapter'),safe_serialization=True)
            tok.save_pretrained(str(out/'best_adapter'))
            (out/'training_metrics.json').write_text(json.dumps({'best_validation_cross_entropy':best,
              'train_rows':len(train),'val_rows':len(val),'label_token_ids':[v[0] for v in ids],
              'steps':step,'seed':args.seed},indent=2),encoding='utf-8')
        if args.max_steps>0 and step>=args.max_steps: break
    print('SAVED',out/'best_adapter')

if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('--cluster',choices=CLUSTERS,required=True)
    p.add_argument('--epochs',type=int,default=1)
    p.add_argument('--learning-rate',type=float,default=1e-4)
    p.add_argument('--gradient-accumulation',type=int,default=4)
    p.add_argument('--max-prompt-tokens',type=int,default=2048)
    p.add_argument('--max-steps',type=int,default=0,help='Set 1-2 for smoke test; 0 = full run')
    p.add_argument('--log-every',type=int,default=25)
    p.add_argument('--seed',type=int,default=42)
    main(p.parse_args())
