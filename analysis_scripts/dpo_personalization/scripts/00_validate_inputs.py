## Anna Mokhova
from collections import Counter
from common import INPUTS, AXES, CLUSTERS, clean, rows


def main():
    all_ratings = list(rows(INPUTS/'combined_annotation_am_filtered.csv'))
    pair_rows = list(rows(INPUTS/'CodePref_filtered.csv'))
    cluster_rows = list(rows(INPUTS/'annotator_cluster_membership.csv'))
    membership = {r['annotator_id']: r['cluster'] for r in cluster_rows}
    assert len(all_ratings) == len(pair_rows) == 2436, 'Input files differ from expected 2,436 rows'
    assert len(membership) == len(cluster_rows) == 73, 'Unexpected cluster-membership count'
    assert set(membership.values()) == set(CLUSTERS.values())
    ids = Counter()
    texts = Counter()
    axes = Counter()
    for index, row in enumerate(all_ratings):
        axis = row['Preference_type'].strip().lower()
        assert axis in AXES, f'Unexpected axis {index}: {axis}'
        axes[axis] += 1
        assert clean(row['Code_A']) and clean(row['Code_B']), f'Missing code row {index}'
        for slot in ('1st','2nd','3rd'):
            person = row[f'Annotator_ID_{slot}']
            assert person in membership, f'Unmapped annotator {person!r} row {index}'
            rating = clean(row[f'Annotator_Selected_{slot}'])
            assert rating in {'0','1','2','3','4','5'}, f'Bad label {rating!r} row {index}'
            ids[membership[person]] += 1
            if clean(row[f'FreeText_Ann_{slot}']): texts[membership[person]] += 1
    print('Validated input rows:',len(all_ratings),'axes',dict(axes))
    print('Annotators per cluster:',dict(Counter(membership.values())))
    print('Rating events:',dict(ids),'Human free-text rationales:',dict(texts))
    print('Passed. All 73 annotators are mapped. All 7,308 numeric ratings are valid 0..5.')

if __name__ == '__main__': main()
