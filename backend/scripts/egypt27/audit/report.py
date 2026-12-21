"""Regenerate the report from SQL exports and measured host results, from backend/."""
from pathlib import Path
import csv
import json
from collections import Counter

out = Path('../docs/audit/egypt27/reconciliation')
private = Path('.places-data/egypt27/audit')


def read(name):
    return json.loads((out / (name + '.json')).read_text(encoding='utf-8-sig'))


def save(name, obj):
    (out / (name + '.json')).write_text(json.dumps(obj, ensure_ascii=False, indent=2) + '\n', encoding='utf8')


def rows(name):
    with (out / (name + '.csv')).open(encoding='utf-8-sig', newline='') as f:
        return list(csv.DictReader(f))


state = read('verified-state')
areas = rows('geographic-coverage')
targets = {'EG-C': 40000, 'EG-GZ': 25000, 'EG-ALX': 20000}
totals = {}
for region in sorted(set(x['region'] for x in areas)):
    subset = [x for x in areas if x['region'] == region]
    n = sum(int(x['after']) for x in subset)
    totals[region] = dict(areas=len(subset), before=sum(int(x['before']) for x in subset), visible=n,
                          empty=sum(x['after']=='0' for x in subset), thin=sum(0<int(x['after'])<5 for x in subset),
                          target=targets.get(region), upperBoundPct=round(100*n/targets[region],3) if region in targets else None)
assert len(totals)==27 and len(areas)==state['areas']
assert sum(x['visible'] for x in totals.values())==state['visible']
dispositions = Counter()
for row in rows('exclusion-reasons'):
    dispositions[row['disposition']] += int(row['n'])
assert sum(dispositions.values())==state['priorRaw']
assert sum(int(x['observations']) for x in rows('remaining-queue'))==state['legacyPending']
wd = rows('institutions')
heritage = rows('heritage-coverage')
new = len({r['qid'] for r in wd if r['old']=='f'})
ancient = sum(int(r['n']) for r in heritage)
growth = dict(wikidataClaims=len(wd), wikidataNewKeys=new, historicalReferences=ancient,
              totalRetainedWithReferences=state['priorRaw']+len(wd)+ancient,
              uniqueWithReferences=state['priorUnique']+new+ancient)
save('final-catalogue-statistics',dict(before=dict(canonical=27034,visible=25978,brands=100,branches=1034,legacyPending=63690),
     after=state,priorDispositions=dispositions,newResearch=growth,regions=totals,
     recoveries=len(rows('recovered-places')),memberships=len(rows('mall-tenants')),
     delta=dict(canonical=12,visible=11,branches=1,legacyPending=-28)))
save('description-coverage',dict(visible=state['visible'],arabic=state['arabic'],english=state['english'],
     bilingual=state['bilingual'],missingVisible=state['visible']-state['bilingual'],legacy=state['priorDescriptionCount'],
     priorDrafts=state['drafts'],unchangedPairs=state['unchangedDraftPairs'],suppressedDraft=1,
     regenerated=state['drafts']-1-state['unchangedDraftPairs'],method='category, public name and geographic labels'))
before,after = read('search-before'),read('search-after')
assert all(b['ids']==a['ids'] and b['bytes']==a['bytes'] for b,a in zip(before,after,strict=True))
scale = {}
for n in (30000,50000,100000,300000,500000):
    r = read('scale-'+str(n))
    scale[n] = dict(concurrent=r['concurrent'], **{phase:{k:{i:v[i] for i in ('p50','p95','p99')} for k,v in r[phase].items() if isinstance(v,dict)} for phase in ('scan','indexed')})
save('search-performance',dict(httpBefore=before,httpAfter=after,syntheticSQL=scale,
     unit='ms, nearest rank, loopback HTTP or synthetic SQL as marked'))
print(growth,dispositions)
print({k:sum(totals[x][k] for x in targets) for k in ('areas','empty','thin','visible')})
print('research queue',Counter(x['decision'] for x in wd))
print('brand registry',Counter(x['verification_status'] for x in rows('brand-branch-audit')))
