"""
fig4_difficulty_all.py - Fig. 4 variant with the revised difficulty index (test clips, threshold from val).

  D_all = mean confidence of ALL detections >= threshold (TP + FP) x (1 - F1)
  (original index used TP confidences only -> undefined/0 without TPs, ignores confident errors)

Panel A: precision / recall / F1 bars + D_all line (same style as the paper's Fig. 4).
Panel B: mean confidence of correct (TP) vs wrong (FP) detections per species, same order.

Usage: python python/detection/fig4_difficulty_all.py --preds data/predictions/RTDETRv4_L --tag RTDETRv4_L
       (after eval_retrained.py)
Output: outputs/detection/<tag>/Fig4_per_species_test_Dall.png/.pdf + per_species_test_Dall.csv
"""
import argparse, json, os
import numpy as np, pandas as pd
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import eval_retrained as E

ap_ = argparse.ArgumentParser()
ap_.add_argument("--preds", required=True); ap_.add_argument("--tag", required=True)
a = ap_.parse_args()
out = os.path.join(E.REPO, "outputs", "detection", a.tag)
thr = json.load(open(f"{out}/summary.json"))["val"]["best_threshold"]

test = E.split_list("test")
GT = {i: E.load(f"{E.GT_DIR}/{i}.txt", False) for i in test}
PR = {i: E.load(f"{a.preds}/{i}.txt", True) for i in test}
rec, ngt = E.match(test, GT, PR, E.KEEP)
m = lambda x: float(np.mean(x)) if x else np.nan
rows = []
for c in E.KEEP:
    r = [(s, t) for s, t, _ in rec[c] if s >= thr]; n = sum(ngt[c].values())
    tp = [s for s, t in r if t]; fp = [s for s, t in r if not t]
    P = len(tp)/len(r) if r else 0.0; R = len(tp)/n; F = 2*P*R/(P+R) if P+R else 0.0
    rows.append(dict(species=E.NAMES[c], NIS=E.NAMES[c] in E.NIS, n_gt=n, TP=len(tp), FP=len(fp), FN=n-len(tp),
                     precision=P, recall=R, f1=F, conf_TP=m(tp), conf_FP=m(fp), conf_all=m(tp+fp)))
d = pd.DataFrame(rows)
d["difficulty_all"] = d.conf_all * (1 - d.f1)          # NaN only if a species has no detection at all
d = d.sort_values("difficulty_all", na_position="first").reset_index(drop=True)
d.to_csv(f"{out}/per_species_test_Dall.csv", index=False)

plt.rcParams.update({"font.size": 20, "axes.labelsize": 21, "xtick.labelsize": 18, "ytick.labelsize": 20, "legend.fontsize": 19})
x = np.arange(len(d)); w = 0.2
fig, (a1, b1) = plt.subplots(2, 1, figsize=(17, 13.5), sharex=True, gridspec_kw={"height_ratios": [2.2, 1], "hspace": 0.08})

a1.bar(x-w, d.precision, w, label="Precision", color="#1B2A41", edgecolor="black")
a1.bar(x, d.recall, w, label="Recall", color="#3F6C51", edgecolor="black")
a1.bar(x+w, d.f1, w, label="F1-score", color="#C3B530", edgecolor="black")
a1.set_ylabel("Metrics"); a1.set_ylim(0, 1)
a2 = a1.twinx()
a2.plot(x, d.difficulty_all, color="black", marker="o", linewidth=8, markersize=15)
a2.plot(x, d.difficulty_all, color="#8C2D10", marker="o", linewidth=5, markersize=12,
        label="Difficulty (mean conf. of all detections × (1 − F1))")
a2.set_ylabel("Difficulty"); a2.set_ylim(0, 1)
a1.text(0.005, 0.985, "A", transform=a1.transAxes, fontsize=26, fontweight="bold", va="top")
h1, l1 = a1.get_legend_handles_labels(); h2, l2 = a2.get_legend_handles_labels()
a1.legend(h1 + h2, l1 + l2, loc="lower center", bbox_to_anchor=(0.5, 1.01), ncol=4, frameon=False, fontsize=17)

for i, r in d.iterrows():
    if not np.isnan(r.conf_TP) and not np.isnan(r.conf_FP):
        b1.plot([i, i], [r.conf_TP, r.conf_FP], color="#999999", lw=2.5, zorder=1)
b1.scatter(x, d.conf_TP, s=170, color="#3F6C51", edgecolor="black", zorder=3, label="Correct detections (TP)")
b1.scatter(x, d.conf_FP, s=170, color="#8C2D10", edgecolor="black", marker="D", zorder=3, label="False detections (FP)")
b1.set_ylabel("Mean confidence"); b1.set_ylim(0.45, 1.02); b1.axhline(thr, color="#777777", ls="--", lw=1.5)
b1.text(-0.45, thr+0.01, f"threshold {thr:.2f}", ha="left", va="bottom", fontsize=15, color="#555555")
b1.text(0.005, 0.96, "B", transform=b1.transAxes, fontsize=26, fontweight="bold", va="top")
b1.legend(loc="upper left", bbox_to_anchor=(0.03, 1.02), ncol=2, frameon=False, fontsize=17)

b1.set_xticks(x)
b1.set_xticklabels([f"{E.short(s, n)} ({k})" for s, n, k in zip(d.species, d.NIS, d.n_gt)], rotation=45, ha="right")
for l in b1.get_xticklabels():
    l.set_fontstyle("italic")
for e in ("png", "pdf"):
    plt.savefig(f"{out}/Fig4_per_species_test_Dall.{e}", dpi=300, bbox_inches="tight")
print(d[["species", "TP", "FP", "f1", "conf_TP", "conf_FP", "difficulty_all"]].round(2).to_string(index=False))
print("->", f"{out}/Fig4_per_species_test_Dall.png")
