## Anna Mokhova
from __future__ import annotations
import csv
import hashlib
import json
import os
import random
import re
from pathlib import Path

ROOT = Path('.')
INPUTS = ROOT / 'src'
DATA = ROOT / 'output' / 'data'
OUTPUTS = ROOT / 'output'
CLUSTERS = {'pragmatic': 'Cluster 1', 'efficient': 'Cluster 2'}
AXES = {'commenting', 'modularity', 'complexity'}
MISSING = {'', 'na', 'n/a', 'nan', 'null', 'none'}
MODEL_ID = os.environ.get('MODEL_ID', 'Qwen/Qwen3-Coder-30B-A3B-Instruct')


def rows(path):
    with Path(path).open('r', encoding='utf-8-sig', newline='') as handle:
        yield from csv.DictReader(handle)


def write_jsonl(path, records):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open('w', encoding='utf-8') as handle:
        for rec in records:
            handle.write(json.dumps(rec, ensure_ascii=False) + '\n')


def read_jsonl(path):
    with Path(path).open('r', encoding='utf-8') as handle:
        for line in handle:
            if line.strip():
                yield json.loads(line)


def clean(value):
    value = str(value or '').strip()
    return '' if value.lower() in MISSING else value


def pair_id(a, b):
    blobs = sorted((hashlib.sha256(a.encode()).hexdigest(), hashlib.sha256(b.encode()).hexdigest()))
    return hashlib.sha256(('|'.join(blobs)).encode()).hexdigest()[:20]


def split_for_pair(id_value, seed=42, dev_fraction=0.10):
    h = hashlib.sha256(f'{seed}|{id_value}'.encode()).digest()
    return 'val' if int.from_bytes(h[:8], 'big') / (2 ** 64) < dev_fraction else 'train'


def preference_sides(axis):
    return {
        'commenting': ('minimal commenting', 'extensive commenting'),
        'modularity': ('monolithic or fewer larger modules', 'more smaller modules'),
        'complexity': ('more computationally complex code', 'less computationally complex code'),
    }[axis]


def truncate_code_pair(rec, tokenizer, max_prompt_tokens, reserve_tokens=350):
    """Keep *both* snippets visible when their joint token count is too long.

    Truncate long snippets symmetrically (head + tail). Reserving chat/prompt
    overhead avoids silently dropping all of Code A via tokenizer left-truncation.
    The same function is used for LLM-negative generation and DPO training.
    """
    a = tokenizer.encode(rec['code_a'], add_special_tokens=False)
    b = tokenizer.encode(rec['code_b'], add_special_tokens=False)
    budget = max(128, max_prompt_tokens - reserve_tokens)
    if len(a) + len(b) <= budget:
        return rec
    cap_a = min(len(a), budget // 2)
    cap_b = min(len(b), budget // 2)
    remainder = budget - cap_a - cap_b
    if remainder:
        add_a = min(max(0,len(a)-cap_a),remainder)
        cap_a += add_a
        cap_b += min(max(0,len(b)-cap_b), remainder-add_a)
    def clip(ids, cap):
        if len(ids)<=cap:return tokenizer.decode(ids,skip_special_tokens=False)
        half=max(1,cap//2)
        return (tokenizer.decode(ids[:half],skip_special_tokens=False)
                + '\n# [middle of snippet omitted for context limit]\n'
                + tokenizer.decode(ids[-(cap-half):],skip_special_tokens=False))
    return {**rec, 'code_a':clip(a,cap_a),'code_b':clip(b,cap_b)}


def code_context(rec):
    axis = rec['axis']
    a, b = preference_sides(axis)
    return (f'Compare two Python code alternatives for the {axis} dimension.\n'
            f'A-side: {a}. B-side: {b}.\n'
            'The scale is 0..5, with 0 = strong preference for code A, '
            '5 = strong preference for code B, and intermediate scores expressing degrees of preference.\n'
            f'CODE A:\n```python\n{rec["code_a"]}\n```\n'
            f'CODE B:\n```python\n{rec["code_b"]}\n```')


def label_messages(rec):
    return [{'role':'system','content':'You are assessing code-style preferences. Reply with exactly one digit: 0, 1, 2, 3, 4, or 5.'},
            {'role':'user','content':code_context(rec)+'\nWhat is the preference score?'}]


def rationale_messages(rec):
    return [{'role':'system','content':'Explain a code-style preference in natural language, concisely and specifically.'},
            {'role':'user','content':code_context(rec)+f'\nThe human assessor gave a preference score of {rec["score"]}/5. Explain the assessor\'s preference in 1-3 sentences.'}]


def load_model(adapter=None, train=False):
    import torch
    from transformers import AutoTokenizer, AutoModelForCausalLM
    tokenizer = AutoTokenizer.from_pretrained(MODEL_ID, trust_remote_code=False)
    if tokenizer.pad_token_id is None:
        tokenizer.pad_token = tokenizer.eos_token
    tokenizer.padding_side = 'left'
    if not torch.cuda.is_available():
        raise RuntimeError('Training/inference requires CUDA GPU. Data preparation works locally on Windows CPU.')
    model = AutoModelForCausalLM.from_pretrained(MODEL_ID, torch_dtype=torch.bfloat16,
                                                device_map={'': torch.cuda.current_device()},
                                                trust_remote_code=False)
    if adapter:
        from peft import PeftModel
        model = PeftModel.from_pretrained(model, str(adapter), is_trainable=train)
    if train:
        model.gradient_checkpointing_enable()
        model.config.use_cache = False
        model.train()
    else:
        model.eval()
    return tokenizer, model


def add_lora(model):
    from peft import LoraConfig, get_peft_model
    config = LoraConfig(r=8, lora_alpha=16, lora_dropout=0.05, bias='none', task_type='CAUSAL_LM',
                        target_modules=['q_proj','k_proj','v_proj','o_proj'])
    model = get_peft_model(model, config)
    model.print_trainable_parameters()
    return model


def seeded(seed=42):
    random.seed(seed)
    try:
        import torch
        torch.manual_seed(seed)
        torch.cuda.manual_seed_all(seed)
    except ImportError:
        pass


def generation_text(tokenizer, model, messages, max_new_tokens=192):
    import torch
    prompt = tokenizer.apply_chat_template(messages, tokenize=False, add_generation_prompt=True)
    inp = tokenizer(prompt, return_tensors='pt').to(model.device)
    with torch.inference_mode():
        result = model.generate(**inp, max_new_tokens=max_new_tokens, do_sample=False,
                                pad_token_id=tokenizer.pad_token_id)
    return tokenizer.decode(result[0,inp.input_ids.shape[-1]:], skip_special_tokens=True).strip()
