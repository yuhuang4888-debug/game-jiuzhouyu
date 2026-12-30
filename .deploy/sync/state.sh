#!/bin/bash
echo "== procs =="
ps -eo pid,args | grep -E 'PayServer2|AdminServer|api_server.py' | grep -v grep
echo "== cwd =="
for p in $(ps -eo pid,args | grep -E 'PayServer2|AdminServer|api_server.py' | grep -v grep | awk '{print $1}'); do
  echo "$p $(readlink /proc/$p/cwd) $(tr '\0' ' ' < /proc/$p/cmdline | cut -c1-100)"
done
echo "== ports =="
ss -lntp | grep -E ':889[0-9]|:890[0-9]'
echo "== logs =="
tail -n 3 /data/gm/payserver2.log 2>/dev/null
tail -n 3 /data/gm/admin.log 2>/dev/null
tail -n 3 /data/api_server.log 2>/dev/null
