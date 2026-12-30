#!/bin/bash
P_PAY="$1"; P_ADMIN="$2"; P_API="$3"; TAG="$4"
TS=$(date +%Y%m%d%H%M%S)
echo "===== verify $TAG ports=$P_PAY/$P_ADMIN/$P_API ====="
echo "-- ports --"
ss -lntp 2>/dev/null | grep -E ":$P_PAY |:$P_ADMIN |:$P_API " || echo "PORT_MISSING"
echo -n "pay_channels: "; curl -s -m 4 "http://127.0.0.1:$P_API/api/api.php?method=pay_channels"; echo
echo -n "admin login: "; curl -s -m 4 -o /tmp/vlogin.html -w '%{http_code} ' -X POST -d "user=${ADMIN_USER:-admin}&pass=${ADMIN_PASS:-}" "http://127.0.0.1:$P_ADMIN/login"; head -c 60 /tmp/vlogin.html; echo
echo "-- build title --"
timeout 12 curl -s "http://127.0.0.1:$P_PAY/build?order=DIAGVERIFY${TS}&money=0.01&subject=OLDSHOULDIGNORE" -o /tmp/vbuild.html || true
grep -o '道具-交易订单[^"&<]*' /tmp/vbuild.html | head -2 || echo "NO_TITLE_FOUND"
echo -n "old subject count: "; grep -c 'OLDSHOULDIGNORE' /tmp/vbuild.html || true
echo -n "notify bad sign: "; timeout 6 curl -s -X POST -H 'Content-Type: application/x-www-form-urlencoded' -d 'out_trade_no=TESTBAD&trade_status=TRADE_SUCCESS' "http://127.0.0.1:$P_PAY/notify"; echo
rm -f /tmp/vlogin.html /tmp/vbuild.html
