import fcntl, os, re, sys, signal
from pathlib import Path
from functools import reduce
from operator import xor

def target(root):
    found=[]
    for p in root.glob("card*-*/edid"):
        try:
            data=p.read_bytes()[:128]
        except OSError:
            continue
        if len(data)!=128 or sum(data)%256 or data[:8]!=bytes.fromhex("00ffffffffffff00"):
            continue
        if data[8:12]==bytes.fromhex("09d11c7f") or (data[8:10]==b"\x09\xd1" and b"RL2455" in data):
            found.append(p.parent)
    if len(found)!=1:
        return None,"BenQ 未検出（接続先・映像端子を確認）" if not found else "BenQ 複数検出・停止"
    port=found[0]
    ddc=port/"ddc"
    links=[ddc.resolve()] if ddc.exists() else list(port.glob("i2c-*"))
    if len(links)!=1 or not re.fullmatch("i2c-[0-9]+",links[0].name):
        return None,"BenQ 検出・DDC 経路不明"
    return links[0].name,port.name

def packet():
    body=bytes.fromhex("51 84 03 60 00 12")
    return body+bytes([reduce(xor,body,0x6e)])

def display_power(wake):
    """Only request display power. Never unlock, simulate keys or change timeouts."""
    import subprocess, time
    env=dict(os.environ)
    env.setdefault('XDG_RUNTIME_DIR',f'/run/user/{os.getuid()}')
    env.setdefault('DBUS_SESSION_BUS_ADDRESS','unix:path='+env['XDG_RUNTIME_DIR']+'/bus')
    env['LC_ALL']='C'
    def call(*cmd):
        try:
            r=subprocess.run(cmd,env=env,stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,
                             stderr=subprocess.DEVNULL,text=True,timeout=1.3)
            return r.stdout.strip() if not r.returncode else None
        except (OSError,subprocess.TimeoutExpired,UnicodeError):
            return None
    prop=['org.gnome.Mutter.DisplayConfig','/org/gnome/Mutter/DisplayConfig',
          'org.gnome.Mutter.DisplayConfig','PowerSaveMode']
    def get():
        return call('busctl','--user','get-property',*prop)
    state=get()
    if state=='i 0':
        return 'mutter-on'
    if state in ('i 1','i 2','i 3'):
        if not wake:
            return 'mutter-off'
        if call('busctl','--user','set-property',*prop,'i','0') is None:
            return 'mutter-failed'
        time.sleep(1)
        return 'mutter-awake' if get()=='i 0' else 'mutter-pending'
    # Run in the user's graphical session environment, without importing it.
    prefix=['systemd-run','--user','--quiet','--wait','--pipe','--collect','xset']
    status=call(*prefix,'q') or ''
    if 'Monitor is On' in status:
        return 'x11-on'
    if re.search(r'Monitor is (Off|Suspend|Standby)',status):
        if not wake:
            return 'x11-off'
        if call(*prefix,'dpms','force','on') is None:
            return 'x11-failed'
        time.sleep(1)
        return 'x11-awake' if 'Monitor is On' in (call(*prefix,'q') or '') else 'x11-pending'
    return 'unknown'

def main():
    signal.alarm(11)
    if len(sys.argv)!=2 or sys.argv[1] not in ('check','wake','return'):
        return 2
    action=sys.argv[1]
    state=display_power(action!='check')
    print('POWER='+state,flush=True)
    if action=='wake':
        return 3 if state.endswith(('-failed','-pending')) else 0
    bus,detail=target(Path("/sys/class/drm"))
    if not bus:
        print(detail)
        return 1
    print(detail,bus,file=sys.stderr)
    dev=Path("/dev")/bus
    try:
        fd=os.open(dev,os.O_RDWR)
        try:
            fcntl.ioctl(fd,0x0703,0x37)
            if sys.argv[1]=="check":
                print("BenQ 検出・制御ポート利用可",bus)
                return 0
            if sys.argv[1]!="return":
                return 2
            msg=packet()
            if os.write(fd,msg)!=len(msg):
                print("HDMI 2 送信不完全")
                return 1
            print("HDMI 2 送信済み（表示は要確認）")
            return 0
        finally:
            os.close(fd)
    except FileNotFoundError:
        print("デバイスなし",dev,"（i2c-dev）")
    except PermissionError:
        print("権限不足",dev)
    except OSError as ex:
        print("DDC 通信エラー",bus,ex.errno)
    return 1
if __name__=="__main__":
    sys.exit(main())
