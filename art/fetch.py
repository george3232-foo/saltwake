"""Restore missing CC0 originals from the reviewed Saltwake acquisition register."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.parse import urlsplit
from tempfile import NamedTemporaryFile
import hashlib
import json
import subprocess

BASE = Path(__file__).resolve().parent
ROOT = BASE.parent


def check(path, item):
    if path.stat().st_size != item['bytes']:
        raise ValueError(f'Unexpected file size: {path}')
    with path.open('rb') as data:
        if hashlib.file_digest(data, 'sha256').hexdigest() != item['sha256']:
            raise ValueError(f'File differs from the acquisition register: {path}')


def restore(item):
    target = (ROOT / item['file']).resolve()
    url = item['source']
    src = urlsplit(url)
    if src.scheme != 'https' or src.netloc != 'dl.polyhaven.org':
        raise ValueError(url)
    if not any(target.is_relative_to(folder) for folder in (BASE/'source', ROOT/'game/world')):
        raise ValueError(target)
    if target.exists():
        check(target,item)
        return 'Verified ' + item['file']
    target.parent.mkdir(parents=True,exist_ok=True)
    with NamedTemporaryFile(dir=target.parent,delete=False) as scratch:
        partial = Path(scratch.name)
    try:
        subprocess.run(['curl','-A','Saltwake private game development 1.0','-fsS',
                        '--max-time','80','--retry','2',url,'-o',str(partial)],check=True)
        check(partial,item)
        partial.replace(target)
    finally:
        partial.unlink(missing_ok=True)
    return 'Restored ' + item['file']


if __name__=='__main__':
    with ThreadPoolExecutor(max_workers=4) as pool:
        for line in pool.map(restore,json.loads((BASE/'acquisition.json').read_text())):
            print(line,flush=True)