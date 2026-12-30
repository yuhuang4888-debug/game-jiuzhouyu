#!/bin/bash
echo "=== HOST $(hostname) ==="
for d in /data/gm /data/ljwh/gm /data; do
  [ -d "$d" ] || continue
  if [ -f "$d/api_server.py" ] || [ -f "$d/PayServer2.java" ]; then
    echo "===== DIR $d"
    ls -la "$d" | grep -E 'PayServer2|AdminServer|api_server|pay.properties|gm.properties|\.jar$' | awk '{print $5, $6, $7, $8, $9}'
    echo "-- pay.properties --"
    grep -nE '^(alipay_|order_prefix|wxpay_)' "$d/pay.properties" 2>/dev/null
    echo "-- gm.properties --"
    grep -nE 'admin_user|admin_pass|gm_port|admin_port' "$d/gm.properties" 2>/dev/null
    grep -nE 'admin_user|admin_pass' "$d/"*.properties 2>/dev/null | grep -v pay.properties
    echo "-- admin init hint --"
    grep -noE 'admin/[A-Za-z0-9@_.*!-]+' "$d/api_server.py" 2>/dev/null | head -3
  fi
done
echo "=== PROCESSES ==="
ps -eo pid,args | grep -E 'PayServer2|AdminServer|api_server.py' | grep -v grep
echo "=== PORTS ==="
(ss -lntp 2>/dev/null || netstat -lntp 2>/dev/null) | grep -E ':889[0-9]|:890[0-9]'
echo "=== JAVA ==="
ls -d /opt/jdk8 /usr/lib/jvm/* 2>/dev/null
which javac java 2>/dev/null
