#!/usr/bin/env python3
# Makes lk2nd turn on the Atmel touchscreen of a Redmi 4 Prime with the EBBG
# panel. Needed only to use the touchscreen with Nura's own kernel.
#   python3 patch_lk2nd.py lk2nd-msm8953.img lk2nd-atmel-patched.img
import os, struct, sys
src = os.path.expanduser(sys.argv[1])
dst = os.path.expanduser(sys.argv[2])
d = bytearray(open(src, 'rb').read())
old, new = b'edt,edt-ft5336\0', b'atmel,maxtouch\0'
hits, i = [], d.find(b'\xd0\x0d\xfe\xed')
while i != -1:
    size = struct.unpack('>I', d[i+4:i+8])[0]
    blob = bytes(d[i:i+size])
    if b'xiaomi,markw\0' in blob:
        node = blob.find(b'mdss,nt35596-ebbg\0')
        p = blob.find(old, node) if node != -1 else -1
        if p != -1:
            hits.append(i + p)
    i = d.find(b'\xd0\x0d\xfe\xed', i + 4)
if len(hits) != 1:
    sys.exit('Not patched: expected 1 match, found %d' % len(hits))
d[hits[0]:hits[0]+len(old)] = new
open(dst, 'wb').write(d)
print('Patched OK at offset', hits[0])
