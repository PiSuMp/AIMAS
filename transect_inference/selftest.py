"""
selftest.py - check that this installation reproduces the predictions that were scored in Revision I.

Runs the model on 4 annotated test images (selftest/images) and compares with the predictions made on the
training machine (selftest/reference_labels, 2026-12-02). Boxes are matched by class and IoU;
small numeric differences between GPUs/CPU are normal, missing or extra confident boxes are not.
"""
import os, sys
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
from aimas_model import load_model, detect  # noqa: E402


def read(lines):
    return [(int(p[0]), *map(float, p[1:6])) for p in (l.split() for l in lines) if p]


def iou(a, b):
    ax0, ay0, ax1, ay1 = a[1]-a[3]/2, a[2]-a[4]/2, a[1]+a[3]/2, a[2]+a[4]/2
    bx0, by0, bx1, by1 = b[1]-b[3]/2, b[2]-b[4]/2, b[1]+b[3]/2, b[2]+b[4]/2
    i = max(0, min(ax1, bx1)-max(ax0, bx0)) * max(0, min(ay1, by1)-max(ay0, by0))
    u = a[3]*a[4] + b[3]*b[4] - i
    return i/u if u else 0


net, tf, dev = load_model(sys.argv[1] if len(sys.argv) > 1 else "auto")
print(f"device: {dev}\n")
ok_all = True
for f in sorted(os.listdir(os.path.join(HERE, "selftest", "images"))):
    stem = os.path.splitext(f)[0]
    new = read(detect(net, tf, dev, Image.open(os.path.join(HERE, "selftest", "images", f)).convert("RGB")))
    ref = read(open(os.path.join(HERE, "selftest", "reference_labels", stem + ".txt")).read().splitlines())
    # every reference box with conf >= 0.3 must be found again (same class, IoU >= 0.9, |dconf| < 0.05)
    strong = [r for r in ref if r[5] >= 0.3]
    hit = [r for r in strong if any(n[0] == r[0] and iou(n, r) >= 0.9 and abs(n[5] - r[5]) < 0.05 for n in new)]
    extra = [n for n in new if n[5] >= 0.3 and not any(r[0] == n[0] and iou(n, r) >= 0.9 for r in ref)]
    ok = len(hit) == len(strong) and not extra
    ok_all &= ok
    print(f"{'OK  ' if ok else 'FAIL'} {stem}: {len(new)} boxes (reference {len(ref)}); "
          f"confident reference boxes reproduced {len(hit)}/{len(strong)}; unexpected confident boxes {len(extra)}")
print("\nSELF-TEST PASSED - ready to run the transects." if ok_all else
      "\nSELF-TEST FAILED - check the installation (PyTorch version, weights file) before running the transects.")
sys.exit(0 if ok_all else 1)
