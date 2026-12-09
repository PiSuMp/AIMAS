"""
compare_models.py - head-to-head test-set comparison of two retrained detectors with identical evaluation code
(eval_retrained.py: 17 study classes, IoU 0.5, one-to-one matching, each model at ITS OWN val-chosen threshold).

Paired cluster bootstrap over test clips: every resample draws the same clips for both models, so the CI of the
difference accounts for clip-to-clip correlation. Run eval_retrained.py for both tags first.

Usage: python python/detection/compare_models.py --a DeepFish_unfrozen --b RTDETRv4_L
Output: outputs/detection/compare_<a>_vs_<b>/  compare_summary.csv, per_species_f1.csv, compare_test.png/.pdf
"""
import argparse, json, os
import numpy as np, pandas as pd
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import eval_retrained as E

LABEL = {"DeepFish_unfrozen": "YOLOv7", "RTDETRv4_L": "RT-DETRv4-L", "COCOinit_150ep": "YOLOv7 (COCO, frozen)"}
COL = {"DeepFish_unfrozen": "#f2a600", "RTDETRv4_L": "#00b894", "COCOinit_150ep": "#257de0"}  # = training-curve figs

ap_ = argparse.ArgumentParser()
ap_.add_argument("--a", default="DeepFish_unfrozen"); ap_.add_argument("--b", default="RTDETRv4_L")
ap_.add_argument("--B", type=int, default=5000)
a = ap_.parse_args()
BASE = os.path.join(E.REPO, "outputs", "detection")
OUT = os.path.join(BASE, f"compare_{a.a}_vs_{a.b}"); os.makedirs(OUT, exist_ok=True)

test = E.split_list("test"); clips = sorted({E.clip(i) for i in test}); K = len(clips); ci_ = {k: j for j, k in enumerate(clips)}
GT = {i: E.load(f"{E.GT_DIR}/{i}.txt", False) for i in test}
GROUPS = {"All 17 species": E.KEEP,
          "Non-indigenous (9)": [c for c in E.KEEP if E.NAMES[c] in E.NIS],
          "Native (8)": [c for c in E.KEEP if E.NAMES[c] not in E.NIS]}

# per model, per group: TP / FP / GT counts per clip (vectors of length K) -> bootstrap is just reweighting
M = {}
for tag in (a.a, a.b):
    s = json.load(open(os.path.join(BASE, tag, "summary.json")))
    thr, preds = s["val"]["best_threshold"], s["preds"]
    PR = {i: E.load(f"{preds}/{i}.txt", True) for i in test}
    rec, ngt = E.match(test, GT, PR, E.KEEP)
    M[tag] = {"thr": thr, "mAP50": s["test"]["mAP50"], "mAP50_95": s["test"]["mAP50_95"], "g": {}}
    for g, cls in GROUPS.items():
        tp, fp, n = np.zeros(K), np.zeros(K), np.zeros(K)
        for c in cls:
            for sc, t, k in rec[c]:
                if sc >= thr:
                    (tp if t else fp)[ci_[k]] += 1
            for k, v in ngt[c].items():
                n[ci_[k]] += v
        M[tag]["g"][g] = (tp, fp, n)
    print(f"{tag}: threshold {thr:.2f} (from val), preds {preds}")


def prf(tp, fp, n):
    P = tp / np.maximum(tp + fp, 1e-12); R = tp / np.maximum(n, 1e-12)
    return P, R, 2 * P * R / np.maximum(P + R, 1e-12)


rng = np.random.default_rng(20261204)
W = rng.multinomial(K, np.full(K, 1 / K), size=a.B).astype(float)  # B x K clip weights, shared by both models
rows = []
for g in GROUPS:
    vals = {}
    for tag in (a.a, a.b):
        tp, fp, n = M[tag]["g"][g]
        point = prf(tp.sum(), fp.sum(), n.sum())
        boot = prf(W @ tp, W @ fp, W @ n)
        vals[tag] = (point, boot)
    for j, met in enumerate(("Precision", "Recall", "F1")):
        pa, ba = vals[a.a][0][j], vals[a.a][1][j]; pb, bb = vals[a.b][0][j], vals[a.b][1][j]
        d = bb - ba
        rows.append(dict(group=g, metric=met,
                         **{f"{a.a}": pa, f"{a.a}_lo": np.percentile(ba, 2.5), f"{a.a}_hi": np.percentile(ba, 97.5),
                            f"{a.b}": pb, f"{a.b}_lo": np.percentile(bb, 2.5), f"{a.b}_hi": np.percentile(bb, 97.5)},
                         diff=pb - pa, diff_lo=np.percentile(d, 2.5), diff_hi=np.percentile(d, 97.5),
                         share_boot_b_better=float(np.mean(d > 0))))
summ = pd.DataFrame(rows)
for k in ("mAP50", "mAP50_95"):
    summ.loc[len(summ)] = dict(group="All 17 species", metric=k, **{a.a: M[a.a][k], a.b: M[a.b][k]},
                               diff=M[a.b][k] - M[a.a][k])
summ.to_csv(os.path.join(OUT, "compare_summary.csv"), index=False)

# per-species F1 (from eval_retrained outputs, same thresholds)
sp = {t: pd.read_csv(os.path.join(BASE, t, "per_species_test.csv")).set_index("species") for t in (a.a, a.b)}
ps = pd.DataFrame({"NIS": sp[a.b]["NIS"], "n_gt": sp[a.b]["n_gt"], "n_clips": sp[a.b]["n_clips"],
                   f"F1_{a.a}": sp[a.a]["f1"], f"F1_{a.b}": sp[a.b]["f1"]})
ps["diff"] = ps[f"F1_{a.b}"] - ps[f"F1_{a.a}"]
ps.to_csv(os.path.join(OUT, "per_species_f1.csv"))

# ── figure ────────────────────────────────────────────────────────────────────
INK, INK2, GRID = "#191919", "#5c5c5c", "#e6e6e6"
plt.rcParams.update({"font.family": "sans-serif", "font.sans-serif": ["Arial", "Helvetica", "DejaVu Sans"],
                     "font.size": 8, "axes.edgecolor": INK2, "axes.labelcolor": INK, "axes.linewidth": 0.6,
                     "xtick.color": INK2, "ytick.color": INK2, "xtick.major.width": 0.6, "ytick.major.width": 0.6,
                     "axes.spines.top": False, "axes.spines.right": False, "pdf.fonttype": 42})
MM = 1 / 25.4
fig, (axA, axB) = plt.subplots(1, 2, figsize=(174 * MM, 105 * MM), gridspec_kw=dict(width_ratios=[1, 1.25]))

# (a) overall metrics with 95% CIs, model b dodged below model a
items = [("All 17 species", "Precision"), ("All 17 species", "Recall"), ("All 17 species", "F1"),
         ("Non-indigenous (9)", "F1"), ("Native (8)", "F1")]
ylab = ["Precision", "Recall", "F1", "F1, non-indigenous", "F1, native"]
for r, (g, met) in enumerate(items):
    row = summ[(summ.group == g) & (summ.metric == met)].iloc[0]
    for off, tag in ((-0.14, a.a), (0.14, a.b)):
        y = r + off
        axA.plot([row[f"{tag}_lo"], row[f"{tag}_hi"]], [y, y], color=COL[tag], lw=1.4, solid_capstyle="round")
        axA.plot(row[tag], y, "o", ms=5.5, color=COL[tag], mec="white", mew=1.2, zorder=3,
                 label=LABEL[tag] if r == 0 else None)
    star = "" if row.diff_lo > 0 or row.diff_hi < 0 else " (n.s.)"
    axA.text(1.04, r, f"{row['diff']:+.2f}\n[{row.diff_lo:+.2f}, {row.diff_hi:+.2f}]{star}", fontsize=6.8,
             color=INK, va="center", ha="left", transform=axA.get_yaxis_transform(), linespacing=1.3)
axA.set_yticks(range(len(items))); axA.set_yticklabels(ylab); axA.invert_yaxis()
axA.set_xlim(0.4, 0.85); axA.set_xticks(np.arange(0.4, 0.81, 0.1))
axA.set_xlabel("Test score (95% CI, clip bootstrap)")
axA.grid(axis="x", color=GRID, lw=0.6); axA.set_axisbelow(True)
axA.text(1.04, -0.6, f"{LABEL[a.b]} −\n{LABEL[a.a]}\n[paired 95% CI]", fontsize=6.8, color=INK2,
         ha="left", va="bottom", transform=axA.get_yaxis_transform())
axA.text(-0.42, 1.07, "(a)", transform=axA.transAxes, fontsize=9, fontweight="bold", color=INK)

# (b) per-species F1 dumbbell, sorted by model b
ps_ = ps.sort_values(f"F1_{a.b}", ascending=True)
names = [E.short(s, star=bool(ps_.loc[s, "NIS"])) + f"  ({int(ps_.loc[s, 'n_gt'])})" for s in ps_.index]
for y, s in enumerate(ps_.index):
    fa, fb = ps_.loc[s, f"F1_{a.a}"], ps_.loc[s, f"F1_{a.b}"]
    axB.plot([fa, fb], [y, y], color="#c8c8c8", lw=1.2, zorder=1)
    axB.plot(fa, y, "o", ms=5, color=COL[a.a], mec="white", mew=1.0, zorder=3)
    axB.plot(fb, y, "o", ms=5, color=COL[a.b], mec="white", mew=1.0, zorder=4)
axB.set_yticks(range(len(ps_))); axB.set_yticklabels(names, fontsize=7)
for t in axB.get_yticklabels():
    t.set_fontstyle("italic")
axB.set_xlim(-0.02, 1.0); axB.set_xlabel("Test F1 per species")
axB.grid(axis="x", color=GRID, lw=0.6); axB.set_axisbelow(True)
axB.text(-0.52, 1.07, "(b)", transform=axB.transAxes, fontsize=9, fontweight="bold", color=INK)

h, l = axA.get_legend_handles_labels()
fig.legend(h, l, loc="upper center", ncol=2, frameon=False, fontsize=7.5, bbox_to_anchor=(0.5, 1.0))
plt.tight_layout(rect=(0, 0, 1, 0.94), w_pad=4)
for e in ("png", "pdf"):
    plt.savefig(os.path.join(OUT, f"compare_test.{e}"), dpi=600 if e == "png" else None, bbox_inches="tight",
                facecolor="white")

pd.set_option("display.width", 200)
print(summ.round(3).to_string(index=False))
print(ps.sort_values("diff").round(3).to_string())
print("->", OUT)
