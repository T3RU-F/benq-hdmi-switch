from pathlib import Path
import shlex,sys,subprocess
here=Path(__file__).resolve().parent
source=(here/'ddc.py').read_text().split('def packet')[0]+(here/'boot.py').read_text()
compile(source,'boot','exec')
service="""[Unit]
Description=BenQ RL2455 DDC access for the SSH user
After=systemd-udev-trigger.service

[Service]
Type=oneshot
ExecStart=/usr/bin/python3 -I /etc/benq-input-v4/grant.py
TimeoutStartSec=50
NoNewPrivileges=yes
ProtectHome=yes
ProtectSystem=strict
PrivateTmp=yes
"""
timer="""[Unit]
Description=Find BenQ DDC after startup

[Timer]
OnBootSec=15s
AccuracySec=1s
Unit=benq-input-v4.service

[Install]
WantedBy=timers.target
"""
prefix="""set -eu
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
test -d /run/systemd/system

test -x /usr/bin/python3
test -x /usr/bin/setfacl
base=/etc/benq-input-v4
unit=/etc/systemd/system/benq-input-v4
"""
install=prefix+"""
if [ -e "$base" ]; then
 test -f "$base/managed-v4" || exit 7
else
 test ! -e "$unit.service" && test ! -e "$unit.timer" || exit 8
 mkdir -m 755 "$base"
 touch "$base/managed-v4"
fi
umask 022
case "$SUDO_UID" in ""|0|*[!0-9]*) exit 9;; esac
echo "$SUDO_UID" > "$base/uid"
cat > "$base/grant.py" <<'ENDPY'
"""+source+"""
ENDPY
cat > "$unit.service" <<'ENDSVC'
"""+service+"""ENDSVC
cat > "$unit.timer" <<'ENDTIMER'
"""+timer+"""ENDTIMER
systemctl daemon-reload
systemctl start benq-input-v4.service
systemctl enable --now benq-input-v4.timer
systemctl is-enabled benq-input-v4.timer
systemctl is-active benq-input-v4.timer
systemctl show -p Result benq-input-v4.service
"""

off=prefix+'''
if [ -f "$base/managed-v4" ]; then
 systemctl disable --now benq-input-v4.timer
 systemctl stop benq-input-v4.service
elif [ -e "$base" ] || [ -e "$unit.timer" ] || [ -e "$unit.service" ]; then
 exit 8
fi
'''
status=prefix+'''
if [ -f "$base/managed-v4" ]; then
 if systemctl is-enabled --quiet benq-input-v4.timer && systemctl is-active --quiet benq-input-v4.timer; then
  echo ENABLED
 elif ! systemctl is-enabled --quiet benq-input-v4.timer && ! systemctl is-active --quiet benq-input-v4.timer; then
  echo DISABLED
 else echo PARTIAL; fi
elif [ ! -e "$base" ] && [ ! -e "$unit.timer" ] && [ ! -e "$unit.service" ]; then echo ABSENT
else echo UNKNOWN; fi
'''
for name,body in [('enable',install),('disable',off),('status',status)]:
 subprocess.run(['/bin/sh','-n'],input=body,text=True,check=True)
 cmd='test "$(uname -s)" = Linux && '+('sudo -k -S -p "" ' if name!='status' else '')+'/bin/sh -c '+shlex.quote(body)
 (Path(sys.argv[1])/(name+'.txt')).write_text(cmd)