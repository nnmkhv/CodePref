## Anna Mokhova
from __future__ import annotations
import argparse
import json
import random
from pathlib import Path
import torch
import torch.nn.functional as F
from common import CLUSTERS,DATA,OUTPUTS,read_jsonl,load_model,seeded


def make_tokens(tok,rec,answer,max_prompt,max_response,device):
    prompt=tok.apply_chat_template(rec['prompt'],tokenize=False,add_generation_prompt=True)
    p_ids=tok.encode(prompt,add_special_tokens=False)[-max_prompt:]
    a_ids=tok.encode(answer,add_special_tokens=False)[:max_response]
    if not a_ids: raise ValueError('Empty rationale')
    if tok.eos_token_id is not None: a_ids.append(tok.eos_token_id)
    full=torch.tensor([p_ids+a_ids],dtype=torch.long,device=device)
    return full, len(p_ids)


def completion_logp(model,tok,rec,answer,max_prompt,max_response):
    ids, start=make_tokens(tok,rec,answer,max_prompt,max_response,model.device)
    logits=model(input_ids=ids,attention_mask=torch.ones_like(ids),use_cache=False).logits
    shifted=F.log_softmax(logits[0,start-1:-1].float(),dim=-1)
    target=ids[0,start:]
    return shifted.gather(-1,target.unsqueeze(-1)).squeeze(-1).sum()


def main(args):
    seeded(args.seed)
    train=list(read_jsonl(DATA/args.cluster/'dpo_train.jsonl'))
    val=list(read_jsonl(DATA/args.cluster/'dpo_val.jsonl'))
    if not train:raise RuntimeError('Missing LLM rejected rationales. Run 03_generate_llm_rationales.py.')
    for rec in train+val:
        if rec['axis'] not in {'commenting','modularity','complexity'}:
            raise ValueError('Unexpected/readability preference axis in DPO input')
        if not rec.get('chosen') or not rec.get('rejected'):
            raise ValueError('Missing real DPO chosen/rejected rationale')
    source=OUTPUTS/args.cluster/'soft_labels'/'best_adapter'
    if not (source/'adapter_config.json').exists():
        raise FileNotFoundError('Soft-label best_adapter must exist before DPO')
    tok,model=load_model(adapter=source,train=True)
    # Keep a frozen identical soft-label reference. With adapter name 'reference',
    # no base-only reference shortcut is accidentally used.
    model.load_adapter(str(source),adapter_name='reference',is_trainable=False)
    model.set_adapter('default')
    model.enable_input_require_grads()
    model.gradient_checkpointing_enable()
    policy_params=[p for n,p in model.named_parameters() if p.requires_grad and 'default' in n]
    if not policy_params:raise RuntimeError('No policy adapter parameters are trainable')
    optimizer=torch.optim.AdamW(policy_params,lr=args.learning_rate)
    out=OUTPUTS/args.cluster/'dpo_rationales'
    out.mkdir(parents=True,exist_ok=True)
    def single_loss(rec):
        model.set_adapter('reference', inference_mode=True)
        with torch.no_grad():
            ref_c=completion_logp(model,tok,rec,rec['chosen'],args.max_prompt_tokens,args.max_response_tokens)
            ref_r=completion_logp(model,tok,rec,rec['rejected'],args.max_prompt_tokens,args.max_response_tokens)
        model.set_adapter('default')
        pol_c=completion_logp(model,tok,rec,rec['chosen'],args.max_prompt_tokens,args.max_response_tokens)
        pol_r=completion_logp(model,tok,rec,rec['rejected'],args.max_prompt_tokens,args.max_response_tokens)
        logits=args.beta*((pol_c-pol_r)-(ref_c-ref_r))
        return -F.logsigmoid(logits)
    step=0
    best=float('inf')
    for epoch in range(args.epochs):
        random.shuffle(train); model.train();optimizer.zero_grad(set_to_none=True)
        loss_sum=0.0
        for i,rec in enumerate(train,1):
            loss=single_loss(rec)
            (loss/args.gradient_accumulation).backward()
            loss_sum+=loss.detach().item()
            if i%args.gradient_accumulation==0 or i==len(train):
                torch.nn.utils.clip_grad_norm_(policy_params,1.0)
                optimizer.step(); optimizer.zero_grad(set_to_none=True)
                step+=1
                if step%args.log_every==0: print(f'{args.cluster} DPO epoch {epoch+1}, step {step}, loss {loss_sum/i:.4f}',flush=True)
                if args.max_steps>0 and step>=args.max_steps:break
        model.eval()
        with torch.no_grad():
            eval_loss=sum(single_loss(rec).item() for rec in val)/len(val) if val else float('nan')
        model.train()
        print(f'{args.cluster} DPO epoch {epoch+1} val_loss={eval_loss:.4f}',flush=True)
        if eval_loss < best or (not val and epoch==0):
            best=eval_loss
            model.set_adapter('default')
            model.save_pretrained(str(out/'final_adapter'),selected_adapters=['default'],safe_serialization=True)
            tok.save_pretrained(str(out/'final_adapter'))
            (out/'training_metrics.json').write_text(json.dumps({'train':len(train),'val':len(val),
                  'best_val_dpo_loss':best,'steps':step,'soft_label_source':str(source),'beta':args.beta},indent=2),encoding='utf-8')
        if args.max_steps>0 and step>=args.max_steps:break
    print('SAVED',out/'final_adapter')

if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('--cluster',choices=CLUSTERS,required=True)
    p.add_argument('--epochs',type=int,default=1)
    p.add_argument('--learning-rate',type=float,default=5e-6)
    p.add_argument('--beta',type=float,default=.1)
    p.add_argument('--gradient-accumulation',type=int,default=4)
    p.add_argument('--max-prompt-tokens',type=int,default=1600)
    p.add_argument('--max-response-tokens',type=int,default=192)
    p.add_argument('--max-steps',type=int,default=0)
    p.add_argument('--log-every',type=int,default=10)
    p.add_argument('--seed',type=int,default=42)
    main(p.parse_args())
