#!/bin/sh
set -eu
cd "$(dirname "$0")"
case "$1" in check|return|wake) ;; *) exit 2;; esac
exec /usr/bin/ssh -T -o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=3 -o ServerAliveInterval=4 -o ServerAliveCountMax=2 -o ClearAllForwardings=yes -o ForwardAgent=no display-host '
[ "$(uname -s)" = Linux ] || { echo "Linux 以外の接続先・停止"; exit 3; }
command -v python3 >/dev/null || { echo "Python 3 なし"; exit 4; }
exec env PYTHONIOENCODING=utf-8 python3 -s - ' "$1" < linux.py
