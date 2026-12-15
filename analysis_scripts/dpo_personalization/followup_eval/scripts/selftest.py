## Anna Mokhova
from __future__ import annotations
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from new_tasks import TASKS
from structural_compare import score_pair

HERE = Path('followup_eval/scripts')

def run():
    assert len(TASKS)==40 and len({t['id'] for t in TASKS})==40
    a='def f(xs):\n    result=[]\n    for x in xs:\n        result.append(x*2)\n    return result\n'
    b='def f(xs):\n    return [x*2 for x in xs]\n'
    good=score_pair(a,b,'f',min_source=.05,min_shape=.05)
    assert good['valid'] and good['feature_changes'],good
    bad=score_pair('def f(xs):\n    pass\n','this is not Python','f')
    assert not bad['valid']
    with tempfile.TemporaryDirectory() as d:
        root=Path(d);scripts=root/'followup_eval'/'scripts';scripts.mkdir(parents=True)
        for file in ('validate_stage.py','summarize_eval.py'):
            shutil.copyfile(HERE/file,scripts/file)
        for style in ('pragmatic','efficient'):
            folder=root/'output'/style/'humaneval';folder.mkdir(parents=True)
            adapter=root/'output'/style/'dpo_rationales'/'final_adapter';adapter.mkdir(parents=True)
            (adapter/'adapter_config.json').write_text('{}')
            with (folder/'samples.jsonl').open('w') as f:
                for i in range(164):f.write(json.dumps({'task_id':f'HumanEval/{i}','solution':f'def f():\n return {i}'})+'\n')
        subprocess.run([sys.executable,str(scripts/'validate_stage.py')],check=True,stdout=subprocess.DEVNULL,cwd=root)
        for style in ('pragmatic','efficient'):
            folder=root/'output'/'followup_eval'/'humaneval'
            statuses={f'HumanEval/{i}':[{'base_status':'pass' if i < (100 if style=='pragmatic' else 110) else 'fail',
                                        'plus_status':'pass' if i < (80 if style=='pragmatic' else 90) else 'fail'}] for i in range(164)}
            (folder/f'{style}_eval_results.json').write_text(json.dumps({'hash':'test_hash','eval':statuses}))
        subprocess.run([sys.executable,str(scripts/'summarize_eval.py')],check=True,stdout=subprocess.DEVNULL,cwd=root)
        summary=(root/'output'/'followup_eval'/'humaneval'/'pass_at_1_summary.md').read_text()
        assert '60.98%' in summary and '67.07%' in summary and '48.78%' in summary,summary
    print('PASS: 40 unique novel tasks, structural comparison, 164-sample staging, EvalPlus pass@1 parsing.')

if __name__=='__main__':run()
