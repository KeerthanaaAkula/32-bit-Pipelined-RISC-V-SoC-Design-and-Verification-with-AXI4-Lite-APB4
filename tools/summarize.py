from pathlib import Path
import csv,json,re
root=Path(__file__).resolve().parents[1]
logs=root/'reports'
pat=re.compile(r'^PASS case=(\S+) serial=(\d+) retired=(\d+) stores=(\d+) cycles=(\d+) load_stalls=(\d+) memory_stalls=(\d+) redirects=(\d+) fault=(\d+) gpio=([0-9a-f]+)',re.M)
cols=['case','serial','retired','stores','cycles','load_stalls','memory_stalls','redirects','fault','gpio']
rows=[]
for fname in ('regression.log','serial_directed.log'):
 for m in pat.findall((logs/fname).read_text()):
  rows.append(dict(zip(cols,[m[0],*map(int,m[1:-1]),m[-1]])))
manifest=json.loads((root/'programs/manifest.json').read_text())
parallel=[r for r in rows if not r['serial']]
assert len(parallel)==len(manifest) and {r['case'].split('/')[-1] for r in parallel}==set(manifest)
for r in parallel:
 m=manifest[r['case'].split('/')[-1]]
 assert all(r[k]==m[k] for k in ('retired','stores','fault')) and int(r['gpio'],16)==m['gpio']
assert len(rows)==len(parallel)+1
for name,wait in (('bridge',3),('bridge_nowait',0)):
 line=f'PASS bridge transfers=22 writes=10 reads=12 apb_wait_cycles={22*wait} configured_wait={wait}'
 assert line in (logs/f'{name}.log').read_text()
assert 'PASS reset cold_warm=2 one_word_ram=1 one_word_rom=1' in (logs/'reset.log').read_text()
assert 'PASS demo led=08 fault=0' in (logs/'demo.log').read_text()
a=next(r for r in parallel if r['case'].endswith('/directed'))
z=next(r for r in rows if r['serial'])
assert a['retired']==z['retired']
summary={'passed_cpu_programs':len(parallel),'retired_instructions':sum(r['retired'] for r in parallel),
 'completed_stores_checked':sum(r['stores'] for r in parallel),'cycles':sum(r['cycles'] for r in parallel),
 'load_use_stalls':sum(r['load_stalls'] for r in parallel),'memory_wait_cycles':sum(r['memory_stalls'] for r in parallel),
 'control_redirects':sum(r['redirects'] for r in parallel),
 'functional_operation_outcome_bins':sorted(set().union(*(set(m['operations']) for m in manifest.values()))),
 'directed_pipeline_cycles':a['cycles'],'directed_nonoverlap_cycles':z['cycles'],'directed_retired':a['retired'],
 'pipeline_cpi_including_overhead':round(a['cycles']/a['retired'],4),'nonoverlap_cpi_including_overhead':round(z['cycles']/z['retired'],4),
 'cycle_speedup':round(z['cycles']/a['cycles'],4),
 'bridge_test':{'transfers_per_configuration':22,'configured_wait_cycles':[0,3]},
 'reset_test':'PASS (cold and warm, one-word RAM and ROM)','demo_test':'PASS (GPIO LED=0x08)'}
(logs/'summary.json').write_text(json.dumps(summary,indent=2)+'\n')
with (logs/'regression.csv').open('w',newline='') as f:
 writer=csv.DictWriter(f,fieldnames=cols);writer.writeheader();writer.writerows(rows)
print(json.dumps(summary,indent=2))
