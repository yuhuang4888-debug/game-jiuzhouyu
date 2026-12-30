# -*- coding: utf-8 -*-
# 给站点原版 api_server.py 只打两处补丁：order_subject 函数 + pay_url 标题改用 order_subject()
# 保留站点原有的 GAME_HOST/REG_URL/凭证运营单位等定制内容
import sys, io

path = sys.argv[1]
src = io.open(path, 'r', encoding='utf-8').read()

if u'def order_subject(' not in src:
    marker = u'def gen_pay_no(prefix):'
    helper = (u"def order_subject(now=None):\n"
              u"    # 商品标题统一格式：道具-交易订单_yyyy年MM月dd日HH:mm:ss（北京时间）\n"
              u"    t = time.localtime(now if now is not None else time.time())\n"
              u"    return u'道具-交易订单_%04d年%02d月%02d日%02d:%02d:%02d' % (\n"
              u"        t.tm_year, t.tm_mon, t.tm_mday, t.tm_hour, t.tm_min, t.tm_sec)\n\n\n")
    if marker not in src:
        raise SystemExit('marker def gen_pay_no(prefix): not found')
    src = src.replace(marker, helper + marker, 1)

old_expr = u"urllib2.quote(u''.join(unichr(c) for c in (0x975e,0x51e1,0x4ed9,0x9014,0x2d,0x52fe,0x7389)).encode('utf-8'))"
new_expr = u"urllib2.quote(order_subject().encode('utf-8'))"
if old_expr in src:
    src = src.replace(old_expr, new_expr)
elif new_expr not in src:
    raise SystemExit('pay_url subject expr not found')

io.open(path, 'w', encoding='utf-8').write(src)
print('patch ok')
