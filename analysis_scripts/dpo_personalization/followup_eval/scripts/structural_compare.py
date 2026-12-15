## Anna Mokhova
from __future__ import annotations
import ast
import difflib
import io
import tokenize
from collections import Counter

CALL_NAMES={'Counter','deque','defaultdict','heapq','heappush','heappop','heapify','bisect','bisect_left','bisect_right',
            'sorted','sort','min','max','sum','set','list','dict','setdefault','get','update','difference_update',
            'groupby','lru_cache','cache','enumerate','zip','any','all','reversed'}
IGNORE_SHAPE={'Load','Store','Del','Name','arg','Constant','alias','keyword','arguments'}

def analysis(src, expected_function):
    try: tree=ast.parse(src)
    except (SyntaxError,TypeError,ValueError) as e: return {'valid':False,'error':str(e)}
    matches=[n for n in tree.body if isinstance(n,(ast.FunctionDef,ast.AsyncFunctionDef)) and n.name==expected_function]
    if len(matches)!=1: return {'valid':False,'error':f'Expected exactly one top-level {expected_function} definition; found {len(matches)}'}
    stats=Counter()
    called=set(); imports=set()
    for n in ast.walk(tree):
        if isinstance(n,(ast.FunctionDef,ast.AsyncFunctionDef)):stats['functions']+=1
        if isinstance(n,(ast.For,ast.AsyncFor)):stats['for_loops']+=1
        if isinstance(n,ast.While):stats['while_loops']+=1
        if isinstance(n,ast.If):stats['ifs']+=1
        if isinstance(n,(ast.ListComp,ast.SetComp,ast.DictComp,ast.GeneratorExp)):stats['comprehensions']+=1
        if isinstance(n,ast.Try):stats['try_blocks']+=1
        if isinstance(n,(ast.With,ast.AsyncWith)):stats['with_blocks']+=1
        if isinstance(n,ast.Import):imports.update(a.name.split('.')[0] for a in n.names)
        if isinstance(n,ast.ImportFrom) and n.module:imports.add(n.module.split('.')[0])
        if isinstance(n,ast.Call):
            name=n.func.id if isinstance(n.func,ast.Name) else n.func.attr if isinstance(n.func,ast.Attribute) else ''
            if name in CALL_NAMES:called.add(name)
    shape=[type(n).__name__ for n in ast.walk(tree) if type(n).__name__ not in IGNORE_SHAPE]
    try:
        tokens=[t.string for t in tokenize.generate_tokens(io.StringIO(src).readline)
                if t.type not in (tokenize.COMMENT,tokenize.NL,tokenize.NEWLINE,tokenize.INDENT,tokenize.DEDENT,tokenize.ENDMARKER,tokenize.ENCODING)]
    except tokenize.TokenError:
        tokens=src.split()
    return {'valid':True,'stats':dict(stats),'called':sorted(called),'imports':sorted(imports),'shape':shape,'tokens':tokens}

def score_pair(a,b,entry_point,min_source=.30,min_shape=.15):
    x=analysis(a,entry_point);y=analysis(b,entry_point)
    rec={'valid':x['valid'] and y['valid'],'pragmatic_error':x.get('error'),'efficient_error':y.get('error')}
    if not rec['valid']:
        rec.update({'qualified':False,'source_distance':None,'ast_shape_distance':None,'feature_changes':[]})
        return rec
    source_dist=1-difflib.SequenceMatcher(None,x['tokens'],y['tokens'],autojunk=False).ratio()
    shape_dist=1-difflib.SequenceMatcher(None,x['shape'],y['shape'],autojunk=False).ratio()
    changes=[]
    for k in ('functions','for_loops','while_loops','ifs','comprehensions','try_blocks','with_blocks'):
        if x['stats'].get(k,0)!=y['stats'].get(k,0):changes.append(f'{k}: {x["stats"].get(k,0)} vs {y["stats"].get(k,0)}')
    if x['imports']!=y['imports']:changes.append(f'imports: {x["imports"]} vs {y["imports"]}')
    if x['called']!=y['called']:changes.append(f'algorithm-related calls: {x["called"]} vs {y["called"]}')
    rec.update({'source_distance':round(source_dist,4),'ast_shape_distance':round(shape_dist,4),
                'feature_changes':changes,'qualified':source_dist>=min_source and shape_dist>=min_shape and bool(changes),
                'pragmatic_features':{'counts':x['stats'],'imports':x['imports'],'calls':x['called']},
                'efficient_features':{'counts':y['stats'],'imports':y['imports'],'calls':y['called']}})
    return rec
