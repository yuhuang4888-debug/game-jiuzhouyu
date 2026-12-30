#!/bin/bash
set -e
cd /data/gm
cp -p AdminServer.java "AdminServer.java.bak-receipt-$(date +%Y%m%d%H%M%S)"
sed -i \
  -e 's#https://pay\.yb668\.xyz/api/receipt?order=#/api/receipt?order=#g' \
  -e 's#https://pay\.rqsr888\.cn/api/receipt?order=#/api/receipt?order=#g' \
  AdminServer.java
echo "== receipt occurrences =="
grep -c '/api/receipt?order=' AdminServer.java
echo "== remaining external urls =="
grep -o 'https\?://[^"'"'"' ]*' AdminServer.java | sort -u | head -12 || true

JAVAC=$(command -v javac || true)
if [ -z "$JAVAC" ]; then
  for c in /opt/jdk8/bin/javac /usr/lib/jvm/java-1.8.0-alibaba-dragonwell-8.31.30.514-1.1.alnx4.x86_64/bin/javac; do
    [ -x "$c" ] && JAVAC="$c" && break
  done
fi
echo "javac=$JAVAC"
"$JAVAC" -encoding UTF-8 -cp '.:mysql-connector-j-8.0.33.jar' AdminServer.java

jbin=$(ps -eo args | grep -E '/java .* AdminServer$' | grep -v grep | head -1 | awk '{print $1}')
[ -z "$jbin" ] && jbin=$(command -v java)
pids=$(ps -eo pid,args | grep -E '/java .* AdminServer$' | grep -v grep | awk '{print $1}')
[ -n "$pids" ] && kill $pids
sleep 2
cd /data/gm
setsid "$jbin" -cp '.:mysql-connector-j-8.0.33.jar' AdminServer >/data/gm/admin.log 2>&1 </dev/null &
sleep 2
ps -eo pid,args | grep 'AdminServer$' | grep -v grep
echo -n "admin http="; timeout 4 curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8897/; echo
exit 0
