#!/usr/bin/env python3
"""Run the native export at full resolution and retain raw intervals and diagnostics.
Use from a graphical session. --virtual selects a private X11 display on the same GPU.
"""
import argparse, json, pathlib, hashlib, subprocess, re, resource, tempfile, os, sys, time
from pathlib import Path
root=Path(__file__).resolve().parents[1]
arg=argparse.ArgumentParser(description=__doc__)
arg.add_argument('out',type=Path)
arg.add_argument('--virtual',action='store_true')
arg.add_argument('--mode',choices=['replay','verify','trace'],default='trace')
arg.add_argument('--duration',type=int,default=90)
arg.add_argument('--vsync',action='store_true')
arg.add_argument('--fresh',action='store_true',help='Create an empty per-app data and shader cache directory.')
a=arg.parse_args();dest=a.out.resolve();dest.mkdir(parents=True,exist_ok=True)
cmd=[str(root/'dist/Play.sh'),'--fullscreen','--resolution','1920x1080','--audio-driver','Dummy']
if not a.vsync:cmd+=['--disable-vsync']
cmd+=['--','--'+a.mode,'--duration='+str(a.duration),'--out='+str(dest)]
if a.virtual:cmd=['xvfb-run','-a','-s','-screen 0 1920x1080x24 -nolisten tcp']+cmd
def gpu():
    return subprocess.getoutput('nvidia-smi --query-gpu=name,driver_version,temperature.gpu,power.draw,memory.used --format=csv,noheader').strip()
def plugged_in():
    return {str(f.parent.name):f.read_text().strip() for f in Path('/sys/class/power_supply').glob('*/online')}
metadata=dict(ac=plugged_in(),gpu_start=gpu(),virtual=a.virtual,vsync=a.vsync,fresh_app_data=a.fresh,mode=a.mode,utc=time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime()))
for filename in ('Saltwake.pck','Saltwake.x86_64'):
    with (root/'dist'/filename).open('rb') as f:metadata[filename]=hashlib.file_digest(f,'sha256').hexdigest()
with tempfile.TemporaryDirectory(dir=dest) as tmp,(dest/'runtime.log').open('w') as log:
    env=dict(os.environ)
    if a.fresh:env.update(XDG_DATA_HOME=tmp,XDG_CACHE_HOME=tmp)
    proc=subprocess.run(cmd,stdout=log,stderr=subprocess.STDOUT,env=env,timeout=220,cwd=root)
metadata.update(exit=proc.returncode,rss_kib=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,gpu_end=gpu())
log=(dest/'runtime.log').read_text();ready=re.search('SW ready ([0-9]+)',log)
if ready:metadata['ready_ms']=int(ready.group(1))
raw=dest/({'trace':'timings','replay':'replay','verify':'validation'}[a.mode]+'.json')
if not raw.exists():sys.exit(log[-1500:])
summary=json.loads(raw.read_text()) if a.mode=='verify' else json.loads(subprocess.check_output([sys.executable,root/'bench/trace-report.py',raw]))
metadata.update(summary)
(dest/'report.json').write_text(json.dumps(metadata,indent=2)+'\n')
print(dest.name,metadata['gpu'],metadata.get('ready_ms'),'ms',metadata.get('overall',metadata.get('checks')),metadata.get('failures'),'failures',flush=True)
if 'ERROR:' in log or 'leaked' in log or proc.returncode or metadata.get('failures'):sys.exit(log[-1300:])
assert summary.get('viewport','(1920.0, 1080.0)')=='(1920.0, 1080.0)'
assert summary.get('title',{}).get('px',[1920,1080])==[1920,1080]
assert summary['method']=='forward_plus' and summary['driver']=='vulkan'