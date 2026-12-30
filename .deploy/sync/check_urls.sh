#!/bin/bash
# usage: check_urls.sh <domain> <gm_dir>
DOM="$1"; G="$2"
echo "===== $DOM ($G) ====="
echo "-- pay.properties urls --"
grep -nE '^(alipay_notify_url|alipay_return_url|alipay_forward_notify_url|order_prefix|alipay_enabled|alipay_appid)=' "$G/pay.properties"
echo "-- PayServer2 source constants --"
grep -nE 'baseDir =|int port =|apiBase =' "$G/PayServer2.java" | head -4
echo "-- nginx file(s) --"
FILES=$(grep -rl "game\.$DOM" /www/server/panel/vhost/nginx /www/server/nginx/conf /etc/nginx/conf.d /usr/local/nginx/conf 2>/dev/null | sort -u)
for f in $FILES; do
  echo "FILE: $f"
  awk '/server_name.*game\.'"$DOM"'/{p=1} p{print NR": "$0} p && /^}/{exit}' "$f" | head -80
done
