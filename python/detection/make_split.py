"""
make_split.py — documented, reproducible train/val/test split for retraining the AIMAS YOLOv7 model
(Revision I, R1.1 / E3), following the protocol of Bürgi et al. (2025): split at the VIDEO level
so that no source video contributes frames to more than one partition.

Design
  * grouping unit: GoPro clip ID (GX01xxxx). File tags are ignored, because 16 clips were
    extracted under more than one tag (e.g. GX010124_Pagrus_pagrus / GX010124_Pempheris_rhomboidea).
  * targets: ~70 % train / 10 % val / 20 % test of the annotated boxes, for EACH of the 17 study
    classes as far as the clip structure allows (iterative random search, fixed seed).
  * every study class must occur in val and test.
  * the 12 non-study classes remain in training (29-class model, as originally) and are not optimised.

Output (outputs/splits_rebuilt/; the lists used in the paper are data/splits/): train.txt, val.txt, test.txt (paths relative to the dataset root),
                   split_clips.csv, split_summary.csv
Run: python make_split.py
"""
import os, re, collections
import numpy as np
import pandas as pd

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
LABELS = os.path.join(os.environ.get("AIMAS_DATASET", os.path.join(REPO, "dataset")), "labels")
NAMES = [l.strip() for l in open(os.path.join(REPO, "data", "splits", "class_names.txt")) if l.strip()]
NAMES = [n.rstrip("*") for n in NAMES]
IGNORE = {0, 5, 7, 14, 15, 16, 19, 23, 25, 26, 27, 28}
STUDY = [c for c in range(len(NAMES)) if c not in IGNORE]
TARGET = {"train": 0.70, "val": 0.10, "test": 0.20}
SEED, N_ITER = 20261130, 200
OUT = os.path.join(REPO, "outputs", "splits_rebuilt")   # the lists used in the paper are in data/splits/
os.makedirs(OUT, exist_ok=True)

clip_of = lambda f: re.match(r"(GX\d+)", f).group(1)

# ── per-clip box counts ──────────────────────────────────────────────────────
imgs = sorted(os.path.splitext(f)[0] for f in os.listdir(LABELS) if f.endswith(".txt"))
clip_imgs = collections.defaultdict(list)
box = collections.defaultdict(lambda: np.zeros(len(NAMES)))
for i in imgs:
    c = clip_of(i); clip_imgs[c].append(i)
    for line in open(os.path.join(LABELS, i + ".txt")):
        if line.strip():
            box[c][int(float(line.split()[0]))] += 1
clips = sorted(clip_imgs)
B = np.array([box[c] for c in clips])            # clips x classes
nimg = np.array([len(clip_imgs[c]) for c in clips])
tot = B[:, STUDY].sum(0)

def score(assign):
    s = 0.0
    for k, part in enumerate(("train", "val", "test")):
        m = assign == k
        share = B[m][:, STUDY].sum(0) / tot
        s += np.sum((share - TARGET[part]) ** 2)
        if part != "train":
            s += 10.0 * np.sum(B[m][:, STUDY].sum(0) == 0)        # class absent → heavy penalty
        s += 2.0 * (nimg[m].sum() / nimg.sum() - TARGET[part]) ** 2
    return s

rng = np.random.default_rng(SEED)
best, best_s = None, np.inf
p = [TARGET["train"], TARGET["val"], TARGET["test"]]
for it in range(N_ITER):
    a = rng.choice(3, size=len(clips), p=p)
    # local improvement: try moving each clip once
    s = score(a)
    for _pass in range(4):                       # local search until no single move improves
        improved = False
        for j in rng.permutation(len(clips)):
            cur = a[j]
            for k in (0, 1, 2):
                if k == cur: continue
                a[j] = k; s2 = score(a)
                if s2 < s: s, cur, improved = s2, k, True
                else: a[j] = cur
        if not improved: break
    if s < best_s:
        best, best_s = a.copy(), s

parts = np.array(["train", "val", "test"])[best]
pd.DataFrame({"clip": clips, "partition": parts, "n_images": nimg,
              **{NAMES[c]: B[:, c].astype(int) for c in range(len(NAMES))}}).to_csv(
    os.path.join(OUT, "split_clips.csv"), index=False)

for k in ("train", "val", "test"):
    with open(os.path.join(OUT, f"{k}.txt"), "w") as f:
        for c, pt in zip(clips, parts):
            if pt == k:
                for i in sorted(clip_imgs[c]):
                    f.write(f"./images/{i}.png\n")

rows = []
for k in ("train", "val", "test"):
    m = parts == k
    rows.append(dict(partition=k, clips=int(m.sum()), images=int(nimg[m].sum()),
                     boxes_all=int(B[m].sum()), boxes_study=int(B[m][:, STUDY].sum()),
                     **{NAMES[c]: int(B[m][:, c].sum()) for c in STUDY}))
summ = pd.DataFrame(rows)
summ.to_csv(os.path.join(OUT, "split_summary.csv"), index=False)

print(f"seed {SEED}, best score {best_s:.4f}")
print(summ[["partition", "clips", "images", "boxes_all", "boxes_study"]].to_string(index=False))
share = summ.set_index("partition")[[NAMES[c] for c in STUDY]].T
share = (share / share.sum(1).values[:, None]).round(2)
share["clips_total"] = [int((B[:, c] > 0).sum()) for c in STUDY]
share["clips_test"] = [int(((B[:, c] > 0) & (parts == "test")).sum()) for c in STUDY]
share["clips_val"] = [int(((B[:, c] > 0) & (parts == "val")).sum()) for c in STUDY]
print("\nShare of boxes per study class:")
print(share.to_string())
