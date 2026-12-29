#!/usr/bin/env python3
"""Replay a timed set of X11 mouse and keyboard events on a private Xvfb display."""
import os, subprocess, sys, pathlib, time, tempfile, shutil
D=pathlib.Path(__file__).resolve().parents[1]; out=pathlib.Path(sys.argv[1]).resolve();out.mkdir(exist_ok=True,parents=True)
if len(sys.argv)<3 or sys.argv[2]!='--private-x':
    sys.exit(subprocess.call(['xvfb-run','-a','-s','-screen 0 1920x1080x24 -nolisten tcp',sys.executable,__file__,str(out),'--private-x']))
if '/xvfb-run.' not in os.environ.get('XAUTHORITY',''):sys.exit('Requires isolated Xvfb display')
with tempfile.TemporaryDirectory(dir=out) as home, (out/'native.log').open('w') as log:
    p=subprocess.Popen(['stdbuf','-oL','-eL',D/'dist/Play.sh','--resolution','1280x720','--verbose'],cwd=D,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,env=dict(os.environ,XDG_DATA_HOME=home),text=True)
    def xd(*argv):return subprocess.check_output(['xdotool',*map(str,argv)],text=True).strip()
    def elapse(seconds):
        try:p.wait(timeout=seconds)
        except subprocess.TimeoutExpired:return
        raise RuntimeError('game quit before final input')
    def snap(label):
        elapse(.24)
        subprocess.run(['import','-window',window,'-quality','94',str(out/(label+'.jpg'))],check=True)
    try:
        for line in p.stdout:
            log.write(line);log.flush()
            if 'SW ready' in line:break
        if p.poll() is not None:raise RuntimeError('no window')
        window=xd('search','--onlyvisible','--name','Saltwake').splitlines()[-1]
        xd('windowfocus',window);elapse(.75);snap('title')
        xd('mousemove','--window',window,157,539,'click',1);elapse(.28)
        xd('key','Return');snap('prefs')
        xd('key','Escape');elapse(.28);xd('key','F1');snap('manual');xd('key','Escape');elapse(.27)
        xd('mousemove','--window',window,169,438,'click',1);elapse(.43)
        xd('keydown','Shift_L','keydown','w');elapse(10.84);xd('keyup','w','keyup','Shift_L');snap('at_split')
        xd('key','e');elapse(.42);xd('mousedown',3);elapse(.66);xd('key','2');snap('track')
        xd('click',4,'key','f');elapse(.44);xd('mousemove_relative','--',12,2);snap('inspect')
        xd('click',1);elapse(.21);xd('key','r');snap('reload')
        xd('mouseup',3,'key','c');elapse(.6);snap('crouch')
        xd('key','z');elapse(.81);snap('prone');xd('key','c');elapse(.77);snap('rise')
        xd('key','Escape');snap('pause');xd('key','Down');elapse(.12);xd('key','Return');elapse(.6);snap('retry')
        xd('windowfocus',subprocess.check_output(['xwininfo','-root'],text=True).split('Window id: ')[1].split()[0]);snap('focus_loss')
        xd('windowfocus',window);elapse(.21);xd('key','Escape');elapse(.15);xd('key','Escape');elapse(.27)
        xd('mousemove','--window',window,627,537,'click',1);elapse(.37);snap('back')
        xd('mousemove','--window',window,289,541,'click',1)
        data=p.communicate(timeout=5)[0];log.write(data)
        cfg=pathlib.Path(home)/'godot/app_userdata/Saltwake/settings.cfg'
        if cfg.exists():shutil.copy(cfg,out/'settings.cfg')
        if p.returncode or not cfg.exists() or 'gain=1.2' not in cfg.read_text():raise RuntimeError('Exit or preferences failure')
        print('exit:',p.returncode,'prefs:',cfg.read_text().splitlines()[2:4] if cfg.exists() else 'missing')
    finally:
        if p.poll() is None:
            p.terminate();data=p.communicate(timeout=3)[0];log.write(data)
