#!/bin/bash
# usage: deploy_site.sh <S> <D> <JAVAC> <JAVA> <PORT_PAY> <PORT_ADMIN> <PORT_API> <TAG> [API_PY]
set -e
S="$1"; D="$2"; JAVAC="$3"; JAVA="$4"; P_PAY="$5"; P_ADMIN="$6"; P_API="$7"; TAG="$8"
API="${9:-$D/api_server.py}"
API_DIR=$(dirname "$API")
TS=$(date +%Y%m%d%H%M%S)
PY="env PYTHONHOME=/data/py27 LD_LIBRARY_PATH=/data/py27/lib64 /data/py27/bin/python2.7"

echo "===== deploy $TAG ($D api=$API) $TS ====="
cd "$D"
for f in PayServer2.java AdminServer.java pay.properties; do
  [ -f "$f" ] && cp -p "$f" "$f.bak-$TS"
done
[ -f "$API" ] && cp -p "$API" "$API.bak-$TS"

cp "$S/PayServer2.java" "$D/PayServer2.java"
cp "$S/AdminServer.java" "$D/AdminServer.java"
$PY "$S/patch_api_subject.py" "$API"
$PY -m py_compile "$API"

if ! grep -q '^alipay_forward_notify_url=' "$D/pay.properties"; then
  [ -n "$(tail -c1 "$D/pay.properties")" ] && echo >> "$D/pay.properties"
  echo 'alipay_forward_notify_url=' >> "$D/pay.properties"
fi

echo "-- config check --"
grep -nE '^GAME_HOST|^REG_URL' "$API" | head -2
grep -n 'def order_subject' "$API" | head -1
grep -nE '^(alipay_notify_url|alipay_return_url|alipay_forward_notify_url|order_prefix)=' "$D/pay.properties"

echo "-- compile --"
cd "$D"
$JAVAC -encoding UTF-8 -cp '.:alipay-sdk.jar:bcprov.jar:commons-logging.jar:gson.jar:httpclient.jar:httpcore.jar:commons-codec.jar' PayServer2.java AdminServer.java
echo COMPILE_OK

echo "-- stop old --"
for p in $(ps -eo pid,args | grep -E 'java .*(PayServer2|AdminServer)( |$)' | grep -v grep | awk '{print $1}'); do
  c=$(readlink /proc/$p/cwd 2>/dev/null || true)
  [ "$c" = "$D" ] || continue
  echo "kill pid=$p cwd=$c : $(cat /proc/$p/cmdline 2>/dev/null | tr '\0' ' ' | cut -c1-80)"
  kill $p 2>/dev/null || true
done
for p in $(ps -eo pid,args | grep 'api_server.py' | grep -v grep | awk '{print $1}'); do
  cmd=$(cat /proc/$p/cmdline 2>/dev/null | tr '\0' ' ' || true)
  [ -n "$cmd" ] || continue
  case "$cmd" in
    */data/py27/bin/python*" $API "*)
      case "$cmd" in *deploy_site.sh*) continue ;; esac
      echo "kill api_server pid=$p"; kill $p 2>/dev/null || true ;;
  esac
done
sleep 2

echo "-- start --"
cd "$API_DIR"
setsid nohup $PY "$API" > "$API_DIR/api_server.log" 2>&1 < /dev/null &
sleep 1
cd "$D"
setsid nohup $JAVA -cp .:mysql-connector-j-8.0.33.jar AdminServer > "$D/admin.log" 2>&1 < /dev/null &
setsid nohup $JAVA -cp .:alipay-sdk.jar:bcprov.jar:commons-logging.jar:gson.jar:httpclient.jar:httpcore.jar:commons-codec.jar PayServer2 > "$D/payserver2.log" 2>&1 < /dev/null &
sleep 4

echo "-- processes --"
for p in $(ps -eo pid,args | grep -E 'PayServer2|AdminServer|api_server.py' | grep -v grep | awk '{print $1}'); do
  c=$(readlink /proc/$p/cwd 2>/dev/null || true)
  echo "$p cwd=$c $(cat /proc/$p/cmdline 2>/dev/null | tr '\0' ' ' | cut -c1-110)"
done

echo "-- ports --"
ss -lntp 2>/dev/null | grep -E ":$P_PAY |:$P_ADMIN |:$P_API " || true

echo "-- health --"
echo -n "pay_channels: "; curl -s -m 4 "http://127.0.0.1:$P_API/api/api.php?method=pay_channels"; echo
echo -n "admin login: "; curl -s -m 4 -o /tmp/login_$$.html -w '%{http_code} ' -X POST -d "user=${ADMIN_USER:-admin}&pass=${ADMIN_PASS:-}" "http://127.0.0.1:$P_ADMIN/login"; head -c 60 /tmp/login_$$.html; echo
echo "-- build title --"
timeout 12 curl -s "http://127.0.0.1:$P_PAY/build?order=DIAGSYNC${TS}&money=0.01&subject=OLDSHOULDIGNORE" -o /tmp/diag_build_$$.html || true
grep -o '道具-交易订单[^"&<]*' /tmp/diag_build_$$.html | head -2 || echo "NO_TITLE_FOUND"
echo -n "old subject count: "; grep -c 'OLDSHOULDIGNORE' /tmp/diag_build_$$.html || true
echo -n "notify bad sign: "; timeout 6 curl -s -X POST -H 'Content-Type: application/x-www-form-urlencoded' -d 'out_trade_no=TESTBAD&trade_status=TRADE_SUCCESS' "http://127.0.0.1:$P_PAY/notify"; echo
echo "-- log tail --"
tail -n 2 "$D/payserver2.log" 2>/dev/null || true
tail -n 1 "$D/admin.log" 2>/dev/null || true
tail -n 1 "$API_DIR/api_server.log" 2>/dev/null || true
rm -f /tmp/login_$$.html /tmp/diag_build_$$.html
echo "===== DONE $TAG ====="
