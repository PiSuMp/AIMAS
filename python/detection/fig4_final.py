"""fig4_final.py - manuscript Fig. 4 (Revision I): per-species precision / recall / F1 on the test clips (RT-DETRv4-L,
conf 0.48) with the revised difficulty index D_all = mean confidence of ALL detections >= threshold (TP + FP) x (1 - F1).

Same layout as the submitted Fig. 4 (eval_retrained.py fig4). Input = the per-species table written by
fig4_difficulty_all.py; species with < 20 test boxes in grey.

  python python/detection/fig4_final.py [csv] [out_dir]      -> outputs/figures/Fig4.png/.pdf
"""
import sys, os
import numpy as np
import pandas as pd
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
CSV = sys.argv[1] if len(sys.argv) > 1 else os.path.join(REPO, "outputs", "detection", "RTDETRv4_L", "per_species_test_Dall.csv")
OUT = sys.argv[2] if len(sys.argv) > 2 else os.path.join(REPO, "outputs", "figures")
os.makedirs(OUT, exist_ok=True)
short = lambda n, star=False: f"{n.split('_')[0][0]}. {n.split('_', 1)[1]}" + ("*" if star else "")

d = pd.read_csv(CSV)
d["NIS"] = d.NIS.astype(str).str.lower() == "true"
if d.difficulty_all.isna().any():
    raise SystemExit(f"D_all undefined (no detection at all) for: {list(d.species[d.difficulty_all.isna()])}")
d = d.sort_values("difficulty_all").reset_index(drop=True)

plt.rcParams.update({"font.size": 20, "axes.labelsize": 21, "xtick.labelsize": 18, "ytick.labelsize": 20, "legend.fontsize": 20})
x = np.arange(len(d)); w = 0.2
fig, a1 = plt.subplots(figsize=(17, 8.5))
a1.bar(x - w, d.precision, w, label="Precision", color="#1B2A41", edgecolor="black")
a1.bar(x, d.recall, w, label="Recall", color="#3F6C51", edgecolor="black")
a1.bar(x + w, d.f1, w, label="F1-score", color="#C3B530", edgecolor="black")
a1.set_ylabel("Metrics"); a1.set_ylim(0, 1); a1.set_xticks(x)
a1.set_xticklabels([f"{short(s, n)} ({k})" for s, n, k in zip(d.species, d.NIS, d.n_gt)], rotation=45, ha="right")
for l, k in zip(a1.get_xticklabels(), d.n_gt):
    l.set_fontstyle("italic")
    if k < 20:
        l.set_color("#777777")
a2 = a1.twinx()
a2.plot(x, d.difficulty_all, color="black", marker="o", linewidth=8, markersize=15)
a2.plot(x, d.difficulty_all, color="#8C2D10", marker="o", linewidth=5, markersize=12, label="Difficulty (Conf*(1-F1))")
a2.set_ylabel("Difficulty"); a2.set_ylim(0, 1)
fig.legend(loc="lower center", bbox_to_anchor=(0.5, -0.06), ncol=4, frameon=False)
plt.tight_layout()
for e in ("png", "pdf"):
    plt.savefig(os.path.join(OUT, f"Fig4.{e}"), dpi=300, bbox_inches="tight")
print(d[["species", "n_gt", "TP", "FP", "f1", "conf_TP", "conf_FP", "conf_all", "difficulty_all"]].round(3).to_string(index=False))
print("->", os.path.abspath(os.path.join(OUT, "Fig4.png")))
