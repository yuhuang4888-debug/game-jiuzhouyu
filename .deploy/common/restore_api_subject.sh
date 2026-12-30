#!/bin/bash
set -e
BK="$1"
[ -f "$BK" ] || { echo "backup not found: $BK"; exit 2; }
cd /data/gm
cp -p api_server.py "api_server.py.broken-$(date +%Y%m%d%H%M%S)"
cp -p "$BK" api_server.py
env PYTHONHOME=/data/py27 LD_LIBRARY_PATH=/data/py27/lib64 /data/py27/bin/python2.7 /tmp/patch_api_subject.py /data/gm/api_server.py
env PYTHONHOME=/data/py27 LD_LIBRARY_PATH=/data/py27/lib64 /data/py27/bin/python2.7 -m py_compile /data/gm/api_server.py
echo "== restored constants =="
grep -nE '^GAME_HOST|^REG_URL' api_server.py
grep -n '运营单位' api_server.py | head -1
echo "== restart api_server =="
pids=$(ps -eo pid,args | grep -E '/data/py27/bin/python.*api_server.py' | grep -v grep | awk '{print $1}')
[ -n "$pids" ] && kill $pids
sleep 2
cd /data/gm
setsid env PYTHONHOME=/data/py27 LD_LIBRARY_PATH=/data/py27/lib64 /data/py27/bin/python2.7 /data/gm/api_server.py >/data/gm/api_server.log 2>&1 </dev/null &
sleep 2
ps -eo pid,args | grep 'api_server.py' | grep -v grep
timeout 4 curl -s 'http://127.0.0.1:8899/api/api.php?method=pay_channels'; echo
exit 0
