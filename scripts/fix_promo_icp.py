# -*- coding: utf-8 -*-
"""把 promo 页底部改成规范两行：运营单位 + ICP备案号（各自一行、居中、可点击）"""
import io
import re
import sys

p = sys.argv[1]
s = io.open(p, encoding='utf-8').read()

# 提取公司名与备案号
m = re.search(u'运营单位：([^&<]+)&nbsp;&nbsp;<a href="https://beian\\.miit\\.gov\\.cn/"[^>]*>([^<]+)</a>', s)
if m:
    company, icp = m.group(1).strip(), m.group(2).strip()
elif re.search(u'ICP备|ICP证', s):
    cm = re.search(u'运营单位：([^&<\\n]+)', s)
    im = re.search(u'((?:[\\u4e00-\\u9fa5]{1,6})?ICP[备证][0-9]+号(?:-\\d+)?)', s)
    company = cm.group(1).strip() if cm else u''
    icp = im.group(1).strip() if im else u''
else:
    print('NOT FOUND in', p)
    sys.exit(1)

new = (u'<div style="text-align:center;font-size:12px;color:#8a93b2;padding:16px 10px;line-height:2">'
       u'<div>运营单位：' + company + u'</div>'
       u'<div><a href="https://beian.miit.gov.cn/" target="_blank" rel="noopener" style="color:#8a93b2;text-decoration:none">'
       + icp + u'</a></div></div>')

# 替换旧的整行底部块
old_pat = re.compile(u'<div style="text-align:center;font-size:12px;color:#8a93b2;padding:14px 10px;line-height:1\\.8">.*?</a></div>', re.S)
if old_pat.search(s):
    s = old_pat.sub(new, s, count=1)
else:
    # 兜底：已在两行式则跳过
    if u'运营单位：' in s and re.search(u'padding:16px 10px;line-height:2', s):
        print('ALREADY:', p)
        sys.exit(0)
    s = s.replace(u'</body>', new + u'\n</body>', 1)

io.open(p, 'w', encoding='utf-8').write(s)
print('OK:', p, '|', company, '|', icp)
