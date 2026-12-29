#!/usr/bin/env python3
"""Optional source refresh. Extract only the selected motion tracks from Figshare.
Usage: python3 art/mocap/acquire.py DIRECTORY (existing CSV cache or new scratch dir).
Outputs go to DIRECTORY; compare before replacing the tracked excerpts.
"""
import csv, gzip, hashlib, json, sys, zlib, struct
from itertools import islice
from pathlib import Path

HERE=Path(__file__).resolve().parent
META=json.loads((HERE/'sources.json').read_text())
MARKERS=[side+part for side in 'LR' for part in ('HJC','KJC','AJC','HEE','TOE','SJC','EJC','WRA','WRB','FHD','BHD')]

def checksum(data):return hashlib.sha256(data).hexdigest()

def download(item):
    import requests
    offset=item['zip_offset']; count=item['compressed_size']
    def part(a,b):
        with requests.get(META['download_url'],headers={'Range':f'bytes={a}-{b}'},stream=True,timeout=75) as res:
            if res.status_code!=206 or res.headers.get('Content-Range')!=f"bytes {a}-{b}/{META['archive_bytes']}":
                raise IOError('Server did not return the requested range')
            return res.content
    header=part(offset,offset+1023)
    magic,method,n,e=struct.unpack_from('<4s4xH16xHH',header)
    if magic!=b'PK\x03\x04' or method!=8 or header[30:30+n].decode()!=item['member']:
        raise ValueError('Unexpected archive member')
    first=offset+30+n+e
    return zlib.decompress(part(first,first+count-1),-15)

def extract(path,item,out):
    with path.open('rb') as f:
        if hashlib.file_digest(f,'sha256').hexdigest()!=item['csv_sha256']:raise ValueError(path)
    with path.open(encoding='latin1') as stream:
        rows=csv.reader(stream);header=list(islice(rows,13))
        assert header[2]==['PointFrequency','100'] and header[10][0]=='Time'
        events={r[0]:[float(x) for x in r[1:] if x and 56<=float(x)<67] for r in header[5:9]}
        indices=[header[10].index(k) for k in MARKERS]
        assert all(header[11][i]=='mm' and header[12][i:i+3]==['X','Y','Z'] for i in indices)
        samples=[]
        for row in islice(rows,5500,6801):
            samples.append([float(row[0])]+[float(row[j]) for i in indices for j in range(i,i+3)])
    raw=json.dumps(dict(events=events,markers=MARKERS,frames=samples),separators=(',',':'),allow_nan=False).encode()
    out.write_bytes(gzip.compress(raw,compresslevel=9,mtime=0))
    print(out.name,len(samples),len(MARKERS),checksum(raw))

if __name__=='__main__':
    target=Path(sys.argv[1]);target.mkdir(exist_ok=True,parents=True)
    for it in META['trials']:
        path=target/it['cache_file']
        if not path.exists():
            chunk=download(it)
            if checksum(chunk)!=it['csv_sha256']:raise IOError('Unexpected Figshare file')
            path.write_bytes(chunk)
        extract(path,it,target/(it['clip']+'.json.gz'))
