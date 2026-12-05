# -*- coding: utf-8 -*-
"""把 promo 页底部备案信息做得更醒目（更大字号、更高对比度、加分隔线）"""
import io
import re
import sys

p = sys.argv[1]
s = io.open(p, encoding='utf-8').read()

m = re.search(u'<div style="text-align:center;font-size:12px;color:#8a93b2;padding:[^"]*">.*?</div></div>', s, re.S)
if m:
    block = m.group(0)
    cm = re.search(u'运营单位：([^<]+)', block)
    im = re.search(u'>([^<]*ICP[备证][^<]*)</a>', block)
    company = cm.group(1).strip() if cm else u''
    icp = im.group(1).strip() if im else u''
else:
    cm = re.search(u'运营单位：([^<\\n]+)', s)
    im = re.search(u'((?:[\\u4e00-\\u9fa5]{1,6})?ICP[备证][0-9]+号(?:-\\d+)?)', s)
    company = cm.group(1).strip() if cm else u''
    icp = im.group(1).strip() if im else u''
    block = None

if not company or not icp:
    print('NOT FOUND:', p)
    sys.exit(1)

new = (u'<div style="text-align:center;font-size:13px;color:#b6c2dd;padding:18px 12px 24px;line-height:2.1;'
       u'border-top:1px solid rgba(255,255,255,.08);margin-top:20px">'
       u'<div style="letter-spacing:.3px">运营单位：' + company + u'</div>'
       u'<div style="margin-top:3px"><a href="https://beian.miit.gov.cn/" target="_blank" rel="noopener" '
       u'style="color:#d6e0f5;text-decoration:none;letter-spacing:.3px">' + icp + u'</a></div></div>')

if block:
    s = s.replace(block, new, 1)
else:
    s = s.replace(u'</body>', new + u'\n</body>', 1)

io.open(p, 'w', encoding='utf-8').write(s)
print('OK:', p, '|', company, '|', icp)
