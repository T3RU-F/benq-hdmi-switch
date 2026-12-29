"""Build two local, ad-hoc signed macOS app bundles."""
import os, plistlib, subprocess, tempfile, shutil, zipfile
from pathlib import Path
os.chdir(Path(__file__).resolve().parent)
out=Path('build')
out.mkdir(exist_ok=True)
def run(*args):
    subprocess.run(args, check=True)
def load(file):
    return plistlib.loads(Path(file).read_bytes())
def plist(data,file):
    Path(file).write_bytes(plistlib.dumps(data,sort_keys=False))

with tempfile.TemporaryDirectory() as temp:
    temp=Path(temp)
    icons=temp/'AppIcon.iconset'
    icons.mkdir()
    for size in (16,32,128,256,512):
        for scale in (1,2):
            name=f"icon_{size}x{size}"+('@2x' if scale==2 else '')+'.png'
            subprocess.run(['sips','-z',str(size*scale),str(size*scale),'assets/icon.png','--out',icons/name],stdout=subprocess.DEVNULL,check=True)
    run('/usr/bin/perl','icons.pl',icons,temp/'AppIcon.icns')
    for name in ('Switch','Settings'):
        app=temp/('BenQ'+name+'.app')
        res=app/'Contents/Resources'
        res.mkdir(parents=True)
        info=load('src/'+name+'.plist')
        plist(info,app/'Contents/Info.plist')
        exe=app/'Contents/MacOS'/info['CFBundleExecutable']
        exe.parent.mkdir()
        shutil.copy(temp/'AppIcon.icns',res)
        if name=='Switch':
            shutil.copy(icons/'icon_32x32@2x.png',res/'Menu.png')
            shutil.copy('linux/ddc.py',res/'linux.py')
            shutil.copy('linux/return.sh',res)
        else:
            agent=load('src/agent.plist')
            agent['ProgramArguments'][-1]=agent['ProgramArguments'][-1].replace('@HOME@',str(Path.home()))
            plist(agent,res/'agent.plist')
            run('python3','linux/scripts.py',res)
            with zipfile.ZipFile(res/'payload.zip','w',zipfile.ZIP_DEFLATED) as z:
                for p in (temp/'BenQSwitch.app').rglob('*'):
                    if p.is_file():z.write(p,p.relative_to(temp))
        run('clang','-Wall','-fobjc-arc','-framework','Cocoa','-framework','Carbon','-framework','IOKit','src/'+name+'.m','-o',exe)
        run('codesign','-f','-s','-',app)
        run('codesign','--verify','--strict',app)
        run(exe,'--test')
        dst=out/app.name
        if dst.exists():
            if dst.is_symlink() or not (dst/'Contents/Info.plist').is_file(): raise RuntimeError(dst)
            shutil.rmtree(dst)
        shutil.copytree(app,dst)
