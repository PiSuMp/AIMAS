"""
figS3_thresholds.py - Supplementary Fig. S3: how the two confidence thresholds were chosen on the validation clips.

(a) detection (box level, IoU >= 0.5, 17 study species): precision / recall / F1 vs threshold on the validation set;
    0.48 = maximal F1  (data: outputs/detection/RTDETRv4_L/threshold_sweep_val.csv, from eval_retrained.py)
(b) presence/absence per clip (species present if detected in >= 2 frames): same curves; 0.58 = upper end of the
    F1 plateau 0.53-0.58, light band = clip-bootstrap 95 % of the best threshold
    (data: outputs/detection/RTDETRv4_L/pa_threshold_val_frames/, from pa_threshold_val.py --unit frames)

    python python/detection/figS3_thresholds.py   ->  outputs/figures/FigS3_thresholds.png/.pdf
"""
import os, json
import pandas as pd
import matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt

H = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(H, "..", ".."))
R = os.path.join(REPO, "outputs", "detection", "RTDETRv4_L")
OUT = os.path.join(REPO, "outputs", "figures"); os.makedirs(OUT, exist_ok=True)
det = pd.read_csv(os.path.join(R, "threshold_sweep_val.csv"))
pa_dir = os.path.join(R, "pa_threshold_val_frames")
pa = pd.read_csv(os.path.join(pa_dir, "pa_curve_val.csv"))
pa_test = pd.read_csv(os.path.join(pa_dir, "pa_curve_test.csv"))
s = json.load(open(os.path.join(pa_dir, "summary.json")))
t_det = float(det.loc[det.f1.idxmax(), "threshold"])
assert abs(t_det - 0.48) < 1e-9 and abs(s["best_threshold_val"] - 0.58) < 1e-9

plt.rcParams.update({"font.family": "Arial", "font.size": 8})
fig, axs = plt.subplots(1, 2, figsize=(174 / 25.4, 70 / 25.4), dpi=300, sharey=True)


def curves(ax, c):
    ax.plot(c.threshold, c.f1, "-", color="#257de0", lw=1.6, label="F1")
    ax.plot(c.threshold, c.precision, "-", color="#00b894", lw=1, label="precision")
    ax.plot(c.threshold, c.recall, "-", color="#f47230", lw=1, label="recall")


curves(axs[0], det)
axs[0].axvline(t_det, color="0.3", lw=0.8)
axs[0].text(t_det, 0.02, f" {t_det:.2f}", fontsize=7, va="bottom")
axs[0].set_ylabel("Validation score")
axs[0].set_title("(a) Detection (boxes, IoU ≥ 0.5)", loc="left", fontsize=8, fontweight="bold")

lo, hi = s["bootstrap_95"]; p_lo, best = s["f1_plateau_val"]
axs[1].axvspan(lo, hi, color="0.9", zorder=0)
axs[1].axvspan(p_lo, best, color="0.75", zorder=0)
curves(axs[1], pa)
axs[1].axvline(best, color="0.3", lw=0.8)
axs[1].text(best, 0.02, f" {best:.2f}", fontsize=7, va="bottom")
axs[1].set_title("(b) Presence/absence per clip (≥ 2 frames)", loc="left", fontsize=8, fontweight="bold")

for ax in axs:
    ax.set_xlabel("Confidence threshold"); ax.set_xlim(0.05, 0.95); ax.set_ylim(0, 1.02)
    for sp in ("top", "right"): ax.spines[sp].set_visible(False)
axs[1].legend(frameon=False, fontsize=6.5, loc="lower left")
fig.tight_layout()
for ext in ("png", "pdf"):
    fig.savefig(os.path.join(OUT, f"FigS3_thresholds.{ext}"), dpi=300)
print("F1 det at 0.48:", round(det.f1.max(), 3), "| PA val F1 at 0.58:",
      round(float(pa.set_index("threshold").loc[0.58, "f1"]), 3), "| PA test F1 at 0.58:",
      round(float(pa_test.set_index("threshold").loc[0.58, "f1"]), 3))
