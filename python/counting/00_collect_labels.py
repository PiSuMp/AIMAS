"""
00_collect_labels.py - read every YOLO label file once and write them into one table
(one line per box: "<label file name> cls x y w h conf"), i.e. the content of the published
concatenate_labels.py output (summaryVideos.csv) but with the numeric class kept.
Reading ~26k small files is slow on this disk, so all later steps work from this table.

    python 00_collect_labels.py <labels dir> <output .txt>
"""
import os, sys, time
src, dst = sys.argv[1], sys.argv[2]
files = sorted(f for f in os.listdir(src) if f.endswith(".txt"))
t0 = time.time(); n = 0
with open(dst + ".part", "w") as out:
    for i, f in enumerate(files, 1):
        for line in open(os.path.join(src, f)):
            p = line.split()
            if len(p) >= 6:
                out.write(f"{f} {' '.join(p[:6])}\n"); n += 1
        if i % 2000 == 0:
            print(f"{i}/{len(files)} files, {n} boxes, {time.time()-t0:.0f} s", flush=True)
os.replace(dst + ".part", dst)
print(f"done: {len(files)} files, {n} boxes -> {dst} ({time.time()-t0:.0f} s)")
