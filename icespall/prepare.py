from pathlib import Path
import csv,json
frames=[[] for _ in range(225)]
with open('events.csv') as f:
    for r in csv.DictReader(f):
        frames[int(r['frame'])].append([int(r['index']),*[float(r[k]) for k in ('x','y','u','v')],int(r['layer'])])
Path('events.js').write_text('const changes='+json.dumps(frames,separators=(',',':'))+';')
