"""
pa_threshold_val.py - choose the PRESENCE/ABSENCE confidence threshold for the transect analysis on the
VALIDATION clips (never on the transects or the test clips).

Transect rule (revision, --unit frames, default):
    species present in a video  <=>  detected (>= 1 box with conf >= threshold) in at least 2 different frames
Published rule (--unit boxes; condenseDetections.R + MIN_FISH_COUNT): more than 1 box anywhere in the video
is applied to every annotated clip (all annotated images of one GoPro clip = one "video").
Truth: species present in the clip  <=>  at least one annotated box of that species in the clip.
Scored over all species x clip cells (17 study species), as the published presence/absence metrics.

Threshold = the value with maximal F1 on the 22 validation clips (grid 0.05-0.95, step 0.01); its stability is
shown with a clip bootstrap. The 27 test clips are reported at the chosen threshold for information only.

    python python/detection/pa_threshold_val.py [--preds data/predictions/RTDETRv4_L] [--min-boxes 2]
    -> outputs/detection/RTDETRv4_L/pa_threshold_val_frames/
"""
import argparse, os, json
import numpy as np, pandas as pd
import matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt
import eval_retrained as E

ap_ = argparse.ArgumentParser()
ap_.add_argument("--preds", default=os.path.join(E.REPO, "data", "predictions", "RTDETRv4_L"))
ap_.add_argument("--min-boxes", type=int, default=2, help="published rule: > 1 box  ->  2")
ap_.add_argument("--unit", choices=["boxes", "frames"], default="frames",
                 help="count boxes (published) or distinct frames/images with >= 1 box (revision rule, default)")
ap_.add_argument("--tag", default="RTDETRv4_L")
a = ap_.parse_args()
OUT = os.path.join(E.REPO, "outputs", "detection", a.tag,
                   "pa_threshold_val_" + ("boxes_published_rule" if a.unit == "boxes" else "frames"))
os.makedirs(OUT, exist_ok=True)
GRID = np.round(np.arange(0.05, 0.951, 0.01), 2)


def clip_tables(part):
    imgs = E.split_list(part)
    clips = sorted({E.clip(i) for i in imgs})
    truth = pd.DataFrame(0, index=clips, columns=E.KEEP)
    confs = {(k, c): [] for k in clips for c in E.KEEP}       # all predicted confidences per clip x species
    n_img = pd.Series(0, index=clips)
    for i in imgs:
        k = E.clip(i); n_img[k] += 1
        for b in E.load(f"{E.GT_DIR}/{i}.txt", False):
            if b[0] in E.KEEP:
                truth.loc[k, b[0]] = 1
        best = {}
        for b in E.load(f"{a.preds}/{i}.txt", True):
            if b[0] in E.KEEP:
                if a.unit == "boxes":
                    confs[(k, b[0])].append(b[5])
                else:                                        # one value per image: its most confident box
                    best[b[0]] = max(best.get(b[0], 0), b[5])
        for c, s in best.items():
            confs[(k, c)].append(s)
    conf_arr = {kc: np.array(v) for kc, v in confs.items()}
    return clips, truth, conf_arr, n_img


def predicted(clips, conf_arr, thr):
    return pd.DataFrame({c: [int((conf_arr[(k, c)] >= thr).sum() >= a.min_boxes) for k in clips] for c in E.KEEP},
                        index=clips)


def metrics(t, p, w=None):
    t, p = t.values, p.values
    w = np.ones(len(t)) if w is None else w
    TP = (w[:, None] * ((t == 1) & (p == 1))).sum(); FP = (w[:, None] * ((t == 0) & (p == 1))).sum()
    FN = (w[:, None] * ((t == 1) & (p == 0))).sum(); TN = (w[:, None] * ((t == 0) & (p == 0))).sum()
    P = TP / (TP + FP) if TP + FP else 0; R = TP / (TP + FN) if TP + FN else 0
    F = 2 * P * R / (P + R) if P + R else 0; S = TN / (TN + FP) if TN + FP else 0
    N = TP + FP + FN + TN; po = (TP + TN) / N; pe = ((TP + FN) * (TP + FP) + (FP + TN) * (FN + TN)) / N**2
    return dict(TP=TP, FP=FP, FN=FN, TN=TN, precision=P, recall=R, f1=F, specificity=S, TSS=R + S - 1,
                kappa=(po - pe) / (1 - pe) if pe < 1 else 0, richness_bias=(FP - FN) / w.sum())


res = {}
for part in ("val", "test"):
    clips, truth, conf_arr, n_img = clip_tables(part)
    preds = {t: predicted(clips, conf_arr, t) for t in GRID}
    curve = pd.DataFrame([dict(threshold=t, **metrics(truth, preds[t])) for t in GRID])
    res[part] = dict(clips=clips, truth=truth, preds=preds, curve=curve, n_img=n_img)

val = res["val"]; curve = val["curve"]
# tie-break: F1 is flat over a plateau -> take its UPPER end (stricter threshold; a stricter presence threshold
# performed better in our previous study, and transects have ~20x more frames per unit than validation clips)
plateau = curve.threshold[np.isclose(curve.f1, curve.f1.max())].astype(float)
best = float(plateau.max()); plateau_lo = float(plateau.min())
# bootstrap over validation clips: distribution of the F1-maximising threshold
rng = np.random.default_rng(20261204); K = len(val["clips"]); boots = []
for _ in range(2000):
    w = rng.multinomial(K, np.ones(K) / K).astype(float)
    f = [metrics(val["truth"], val["preds"][t], w)["f1"] for t in GRID]
    boots.append(GRID[int(np.argmax(f))])
boots = np.array(boots)
lo, hi = np.percentile(boots, [2.5, 97.5])

# report
rows = []
for part in ("val", "test"):
    c = res[part]["curve"].set_index("threshold")
    for t in sorted({plateau_lo, best, 0.48, 0.60}):
        rows.append(dict(split=part, threshold=t, **c.loc[t].to_dict()))
tab = pd.DataFrame(rows)
tab.to_csv(f"{OUT}/pa_metrics_selected_thresholds.csv", index=False)
for part in ("val", "test"):
    res[part]["curve"].to_csv(f"{OUT}/pa_curve_{part}.csv", index=False)
summary = dict(rule=f"present if >= {a.min_boxes} {a.unit} with conf >= threshold in the clip", species=len(E.KEEP),
               val_clips=K, val_images_per_clip_median=float(val["n_img"].median()),
               test_clips=len(res["test"]["clips"]), test_images_per_clip_median=float(res["test"]["n_img"].median()),
               best_threshold_val=best, f1_plateau_val=[plateau_lo, best], tie_break="upper end of F1 plateau", bootstrap_95=[float(lo), float(hi)],
               bootstrap_mode=float(pd.Series(boots).mode()[0]), preds=a.preds)
json.dump(summary, open(f"{OUT}/summary.json", "w"), indent=1)
print(json.dumps(summary, indent=1))
pd.set_option("display.width", 200)
print(tab[["split", "threshold", "TP", "FP", "FN", "TN", "precision", "recall", "f1", "TSS", "kappa", "richness_bias"]]
      .round(3).to_string(index=False))

# figure: F1 / precision / recall vs threshold on val, test as thin line
fig, ax = plt.subplots(figsize=(174 / 25.4 / 1.6, 70 / 25.4), dpi=300)
plt.rcParams.update({"font.family": "Arial", "font.size": 8})
for part, ls, lw in (("val", "-", 1.6), ("test", ":", 1.0)):
    c = res[part]["curve"]
    ax.plot(c.threshold, c.f1, ls, color="#257de0", lw=lw, label=f"F1 ({part})")
    if part == "val":
        ax.plot(c.threshold, c.precision, ls, color="#00b894", lw=1, label="precision (val)")
        ax.plot(c.threshold, c.recall, ls, color="#f47230", lw=1, label="recall (val)")
ax.axvspan(lo, hi, color="0.9", zorder=0)
ax.axvspan(plateau_lo, best, color="0.75", zorder=0)
ax.axvline(best, color="0.3", lw=0.8)
ax.text(best, 0.02, f" {best:.2f}", fontsize=7, va="bottom")
ax.set_xlabel("Confidence threshold"); ax.set_ylabel("Presence/absence per clip")
ax.set_ylim(0, 1.02); ax.set_xlim(0.05, 0.95)
for s in ("top", "right"): ax.spines[s].set_visible(False)
ax.legend(frameon=False, fontsize=6.5, loc="lower left")
fig.tight_layout(); fig.savefig(f"{OUT}/pa_threshold_val.png", dpi=300); fig.savefig(f"{OUT}/pa_threshold_val.pdf")
print(f"\n-> {OUT}")
