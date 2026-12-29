import os,stat,subprocess,time
from pathlib import Path
# Only the validated connector's DDC device can receive the named ACL.
def grant():
    root=Path('/sys/class/drm')
    bus,connector=target(root)
    if not bus:
        return False
    device=Path('/dev')/bus
    if not device.exists():
        return False
    info=device.lstat()
    if not stat.S_ISCHR(info.st_mode) or os.major(info.st_rdev)!=89 or os.minor(info.st_rdev)!=int(bus[4:]):
        raise RuntimeError('Unexpected device')
    if target(root)!=(bus,connector):
        return False
    subprocess.run(['/usr/bin/setfacl','-m','u:'+Path('/etc/benq-input-v4/uid').read_text().strip()+':rw',str(device)],check=True)
    print('BenQ ACL OK',connector,bus)
    return True

for attempt in range(20):
    if grant():
        break
    time.sleep(2)
else:
    raise SystemExit('No unique BenQ DDC device')
