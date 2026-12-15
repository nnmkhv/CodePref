## Anna Mokhova
from __future__ import annotations
import argparse
from pathlib import Path
import sys
import json
import numpy as np
import pandas as pd
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.lines import Line2D
from matplotlib.patches import Patch

ROOT = Path('.')
OUT = ROOT / 'output' / 'analysis_preference'
FIG = OUT / 'plots'
RNG = np.random.default_rng(20261124)
AXES = {'commenting':'Commenting','modularity':'Modularity','efficiency':'Efficiency (lower complexity)'}
COL = {'A':'#2676bc','B':'#dc7034'}
GREY='#808080'
BASE_MODELS=['vanilla','pers_A','pers_B']


def boot_means(x, n=2000):
    x=np.asarray(x,float)
    if len(x)==0:
        return (np.nan,np.nan)
    means=np.array([RNG.choice(x,size=len(x),replace=True).mean() for _ in range(n)])
    return np.percentile(means,[2.5,97.5])


def as_arr(frame, **filters):
    q=frame
    for k,v in filters.items():q=q[q[k]==v]
    return q['mean_pref'].to_numpy() if 'mean_pref' in q.columns else q['score'].to_numpy()


def save(fig, name):
    fig.tight_layout()
    fig.savefig(FIG/(name+'.png'),dpi=300,bbox_inches='tight')
    fig.savefig(FIG/(name+'.pdf'),bbox_inches='tight')
    plt.close(fig)


def main():
    p=argparse.ArgumentParser()
    p.add_argument('--prediction-file',default=str(OUT/'model_predictions_validation.csv'))
    p.add_argument('--bootstrap',type=int,default=2000)
    args=p.parse_args()
    FIG.mkdir(parents=True,exist_ok=True)
    ann=pd.read_csv(OUT/'human_ratings_validation.csv',dtype={'pair_id':'str','annotator_id':'str'})
    preds=pd.read_csv(args.prediction_file,dtype={'pair_id':'str'})
    assert set(BASE_MODELS).issubset(preds.model.unique()), set(preds.model.unique())
    for (model,axis),g in preds.groupby(['model','axis']):
        if g.pair_id.duplicated().any():raise ValueError(f'Duplicate predictions for {model}/{axis}')
        if not np.allclose(g[[f'p{i}' for i in range(6)]].to_numpy().sum(axis=1),1.0,atol=1e-5):
            raise ValueError(f'Probabilities do not sum to one: {model}/{axis}')
    assert set(ann['axis'].unique()) == set(AXES)

    profiles=(ann.groupby(['annotator_id','cluster','axis'],as_index=False).score.mean()
               .rename(columns={'score':'mean_pref'}))
    profiles.to_csv(OUT/'human_annotator_profiles_validation.csv',index=False)
    mm=[]
    for (m,a),g in preds.groupby(['model','axis']):
        x=g.score.to_numpy(float)
        lo,hi=boot_means(x,args.bootstrap)
        mm.append(dict(model=m,axis=a,n_pairs=len(g),mean=x.mean(),ci_lo=lo,ci_hi=hi))
    mm=pd.DataFrame(mm)
    mm.to_csv(OUT/'model_means_validation.csv',index=False)

    summary=[]
    for axis in AXES:
        for c in ('A','B'):
            h=as_arr(profiles,axis=axis,cluster=c)
            if not len(h):continue
            row={'axis':axis,'cluster':c,'n_annotators_with_val_ratings':len(h),
                 'human_mean':float(np.mean(h)),'human_median':float(np.median(h)),
                 'human_sd':float(np.std(h,ddof=1)) if len(h)>1 else float('nan'),
                 'human_q1':float(np.percentile(h,25)),'human_q3':float(np.percentile(h,75))}
            for m in ['vanilla',f'pers_{c}']:
                x=as_arr(preds,axis=axis,model=m)
                mean=x.mean()
                row[f'{m}_model_mean']=float(mean)
                row[f'{m}_pct_of_annotators_below']=float((h<mean).mean()*100)
                row[f'{m}_abs_distance_to_human_median']=float(abs(mean-np.median(h)))
                row[f'{m}_distance_in_human_sd']=float(abs(mean-np.median(h))/np.std(h,ddof=1)) if len(h)>1 and np.std(h,ddof=1)>0 else np.nan
            tuned=f'pers_{c}'
            row['change_in_abs_distance_vs_vanilla']=(row[f'{tuned}_abs_distance_to_human_median']-
                                                        row['vanilla_abs_distance_to_human_median'])
            row['tuned_closer_than_vanilla']=row['change_in_abs_distance_vs_vanilla']<0
            summary.append(row)
    pd.DataFrame(summary).to_csv(OUT/'cluster_alignment_summary_validation.csv',index=False)

    sys.path.insert(0,str(ROOT/'scripts'))
    from common import read_jsonl
    lookup={(r.pair_id,r.axis,r.model):r for r in preds.itertuples(index=False)}
    loss_rows=[]
    for style,c in (('pragmatic','A'),('efficient','B')):
        val=list(read_jsonl(ROOT/'output'/'data'/style/'soft_val.jsonl'))
        for rec in val:
            axis='efficiency' if rec['axis']=='complexity' else rec['axis']
            q=np.asarray(rec['soft_labels'],dtype=float)
            target_mean=(q*np.arange(6)).sum()
            for model in preds.model.unique():
                key=(rec['pair_id'],axis,model)
                if key not in lookup:raise ValueError(f'Missing prediction: {key}')
                r=lookup[key]
                pr=np.array([getattr(r,f'p{i}') for i in range(6)])
                loss_rows.append(dict(cluster=c,axis=axis,model=model,pair_id=rec['pair_id'],
                                      n_human_ratings=rec['count'],
                                      soft_ce=-float((q*np.log(np.maximum(pr,1e-12))).sum()),
                                      brier=float(np.square(q-pr).sum()),
                                      absolute_expected_rating_error=abs(float(np.dot(pr,np.arange(6))-target_mean))))
    losses=pd.DataFrame(loss_rows)
    losses.to_csv(OUT/'per_pair_preference_alignment_validation.csv',index=False)
    agg=losses.groupby(['cluster','axis','model'],as_index=False).agg(
        n_pairs=('pair_id','count'),soft_ce=('soft_ce','mean'),brier=('brier','mean'),
        mean_abs_rating_error=('absolute_expected_rating_error','mean'))
    agg.to_csv(OUT/'preference_alignment_metrics_validation.csv',index=False)

    # not independently trained models nor new human subjects.
    workload=ann.groupby(['cluster','axis','annotator_id']).size().groupby(['cluster','axis']).median()
    pseudo=[]
    for axis in AXES:
        for m,c in [('vanilla','A'),('pers_A','A'),('pers_B','B')]:
            x=as_arr(preds,axis=axis,model=m)
            k=max(1,int(workload.loc[(c,axis)]))
            k=min(k,len(x))
            n=48 if c=='A' else 25
            for i in range(n):
                pseudo.append(dict(model=m,axis=axis,pseudo_id=i,
                                   mean_pref=float(RNG.choice(x,k,replace=True).mean()),
                                   effective_n_pairs=k))
    pseudo=pd.DataFrame(pseudo)
    pseudo.to_csv(OUT/'model_bootstrap_pseudo_annotators.csv',index=False)

    series=[('vanilla','Vanilla\nresampled',GREY,.8,lambda axis: as_arr(pseudo,axis=axis,model='vanilla')),
            ('humA','A humans',COL['A'],.45,lambda axis: as_arr(profiles,axis=axis,cluster='A')),
            ('pers_A','A tuned\nresampled',COL['A'],1.,lambda axis: as_arr(pseudo,axis=axis,model='pers_A')),
            ('humB','B humans',COL['B'],.45,lambda axis: as_arr(profiles,axis=axis,cluster='B')),
            ('pers_B','B tuned\nresampled',COL['B'],1.,lambda axis: as_arr(pseudo,axis=axis,model='pers_B'))]
    xs=[0,1.05,1.85,3.0,3.8]
    def configure(ax,a):
        ax.set_title(AXES[a],fontsize=10)
        ax.axhline(0,color='#cccccc',lw=.8)
        ax.set_ylim(-1.1,1.1)
        ax.set_xlim(-.5,4.35)
        ax.set_xticks(xs)
        ax.set_xticklabels([x[1] for x in series],fontsize=6)
        ax.yaxis.grid(True,alpha=.16)
        for sp in ('top','right'):ax.spines[sp].set_visible(False)
    fig,axes=plt.subplots(1,3,figsize=(11,3.8),sharey=True)
    for ax,a in zip(axes,AXES):
        for x0,(tag,label,col,alpha,fun) in zip(xs,series):
            v=fun(a)
            ax.scatter(x0+RNG.uniform(-.17,.17,size=len(v)),v,s=13,alpha=alpha,color=col)
            ax.hlines(np.median(v),x0-.22,x0+.22,color='#202020',lw=1)
        configure(ax,a)
    axes[0].set_ylabel('Preference −1 (A side) to +1 (B side)')
    fig.suptitle('Human validation profiles vs model-prediction resamples (not people)',fontsize=11)
    save(fig,'chart1_beeswarm')
    fig,axes=plt.subplots(1,3,figsize=(11,3.8),sharey=True)
    for ax,a in zip(axes,AXES):
        for x0,(tag,label,col,alpha,fun) in zip(xs,series):
            v=fun(a)
            bp=ax.boxplot([v],positions=[x0],widths=.52,patch_artist=True,showfliers=False)
            bp['boxes'][0].set(facecolor=col,alpha=alpha)
            for med in bp['medians']:med.set_color('#202020')
        configure(ax,a)
    axes[0].set_ylabel('Mean preference')
    fig.suptitle('Human validation profiles vs resampled model ratings',fontsize=11)
    save(fig,'chart2_boxplot')
    fig,axes=plt.subplots(1,3,figsize=(11,3.8),sharey=True)
    for ax,a in zip(axes,AXES):
        for x0,(tag,label,col,alpha,fun) in zip(xs,series):
            v=fun(a)
            if len(np.unique(v))>1:
                parts=ax.violinplot(v,positions=[x0],widths=.46,showextrema=False)
                for body in parts['bodies']:
                    body.get_paths()[0].vertices[:,0]=np.minimum(body.get_paths()[0].vertices[:,0],x0)
                    body.set_facecolor(col);body.set_alpha(alpha*.48);body.set_edgecolor(col)
            ax.scatter(x0+.055+RNG.uniform(0,.17,len(v)),v,s=8,color=col,alpha=alpha)
            q1,med,q3=np.percentile(v,[25,50,75])
            ax.vlines(x0,q1,q3,color='#171717',lw=1.5)
            ax.scatter([x0],[med],s=13,color='white',edgecolor='#171717',zorder=3)
        configure(ax,a)
    axes[0].set_ylabel('Mean preference')
    fig.suptitle('Distribution comparison (human annotators vs model resamples)',fontsize=11)
    save(fig,'chart3_raincloud')
    fig,axes=plt.subplots(1,3,figsize=(11,3.3),sharey=True)
    positions=[4.4,3.3,2.65,1.5,.85]
    for ax,a in zip(axes,AXES):
        for yy,(tag,label,col,alpha,fun) in zip(positions,series):
            v=fun(a);p10,q1,median,q3,p90=np.percentile(v,[10,25,50,75,90])
            ax.hlines(yy,p10,p90,lw=5,alpha=alpha*.5,color=col)
            ax.hlines(yy,q1,q3,lw=5,alpha=alpha,color=col)
            ax.vlines(median,yy-.17,yy+.17,lw=1.2,color='#111111')
        ax.set_title(AXES[a],fontsize=10)
        ax.axvline(0,color='#cccccc',lw=.8)
        ax.set_xlim(-1.05,1.05);ax.set_ylim(.3,4.8)
        ax.set_xticks([-1,-.5,0,.5,1]);ax.xaxis.grid(True,alpha=.18)
        ax.set_yticks(positions);ax.set_yticklabels([s[1] for s in series],fontsize=7)
        for sp in ('top','right'):ax.spines[sp].set_visible(False)
    fig.suptitle('10–90%, IQR, median; model ranges are synthetic pair resamples',fontsize=10)
    save(fig,'chart4_forest')
    fig,axes=plt.subplots(1,3,figsize=(11,3.6),sharey=True)
    for ax,a in zip(axes,AXES):
        for c in ('A','B'):
            h=as_arr(profiles,axis=a,cluster=c)
            if not len(h):continue
            lo,hi=boot_means(h,args.bootstrap)
            mu=np.mean(h)
            ax.errorbar([mu],[1 if c=='A' else 0],xerr=[[mu-lo],[hi-mu]],fmt='o',
                        capsize=3,color=COL[c],label=f'{c} human mean' if a=='commenting' else None)
        for model,y,color in [('vanilla',4,GREY),('pers_A',3,COL['A']),('pers_B',2,COL['B'])]:
            v=mm[(mm.model==model)&(mm.axis==a)].iloc[0]
            ax.errorbar([v['mean']],[y],xerr=[[v['mean']-v['ci_lo']],[v['ci_hi']-v['mean']]],
                        fmt='s',capsize=3,color=color)
        ax.axvline(0,color='#bbb',lw=.7);ax.set_xlim(-1.05,1.05)
        ax.set_title(AXES[a]);ax.set_yticks([0,1,2,3,4]);ax.set_yticklabels(
            ['B human','A human','Efficient tuned','Pragmatic tuned','Vanilla'],fontsize=7)
        ax.xaxis.grid(True,alpha=.15)
    fig.suptitle('Direct means with 95% resampling intervals (validation data)',fontsize=11)
    save(fig,'chart5_means_CI')

    (OUT/'plot_methodology.txt').write_text(
        'Source: original 10% pair-group validation set, excluded from gradient updates but used for checkpoint selection.\n'
        'People: each plotted human dot represents one annotator average over their observed validation ratings for an axis; some annotators have only one validation rating.\n'
        'Models: scores are EXPECTED values of the six restricted rating-token probabilities. Models are deterministic; there is no generated six-bin hard answer.\n'
        'Charts 1–4: each model dot/violin sample is a RESAMPLED model prediction (pseudo-annotator), NOT another human or independent model.\n'
        'Chart 5 is preferred for primary interpretation: means and descriptive percentile bootstrap intervals for models (resampled pairs) and human profiles (resampled annotators).\n'
        'Cluster-specific validation cross-entropy and Brier score are stored in preference_alignment_metrics_validation.csv.\n'
        'Axis complexity is labeled efficiency: 0 favors more complex A, 5 less complex B.\n',encoding='utf-8')
    print('Saved summary tables and five PNG/PDF charts in',FIG)
    print('Direct model-vs-human comparison:',OUT/'cluster_alignment_summary_validation.csv')
    print('Probability alignment metrics:',OUT/'preference_alignment_metrics_validation.csv')

if __name__=='__main__':
    main()
