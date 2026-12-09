"""
eval_retrained.py — evaluation of the retrained YOLOv7 model on the documented clip-level split
(data/splits/{train,val,test}.txt, make_split.py, seed 20261130).

  1. confidence threshold = F1-maximising value on the VALIDATION clips (17 study classes, IoU 0.5)
  2. metrics on the TEST clips at that threshold (and at 0.35 / 0.43 / 0.60 for R1.2):
     precision, recall, F1 with 95% cluster-bootstrap CIs over clips; mAP@0.5 and mAP@0.5:0.95
  3. NIS vs native; per-species table (test) incl. difficulty index; per-species table (val, robustness)
  4. Fig. 3 (confusion matrix) and Fig. 4 (per-species metrics + difficulty) on the test clips

Usage:
  set AIMAS_DATASET=<folder of the Zenodo dataset, containing labels/>     (default: ./dataset)
  python python/detection/eval_retrained.py --preds data/predictions/RTDETRv4_L --tag RTDETRv4_L
  python python/detection/eval_retrained.py --preds data/predictions/YOLOv7_DeepFish_unfrozen --tag DeepFish_unfrozen
  -> outputs/detection/<tag>/
"""
import argparse, os, re, json
import numpy as np
import pandas as pd
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import seaborn as sns

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
DATASET = os.environ.get("AIMAS_DATASET", os.path.join(REPO, "dataset"))   # Zenodo dataset (labels/)
GT_DIR = os.path.join(DATASET, "labels")
SPLITS = os.path.join(REPO, "data", "splits")
NAMES = [l.strip().rstrip("*") for l in open(os.path.join(SPLITS, "class_names.txt")) if l.strip()]
IGNORE = {0, 5, 7, 14, 15, 16, 19, 23, 25, 26, 27, 28}
KEEP = [c for c in range(len(NAMES)) if c not in IGNORE]
NIS = {"Fistularia_commersonii", "Siganus_rivulatus", "Pterois_miles", "Parupeneus_forsskali",
       "Torquigener_hypselogeneion", "Siganus_luridus", "Sargocentron_rubrum",
       "Pempheris_rhomboidea", "Stephanolepis_diaspros"}
clip = lambda s: re.match(r"(GX\d+)", s).group(1)
short = lambda n, star=False: f"{n.split('_')[0][0]}. {n.split('_', 1)[1]}" + ("*" if star else "")

# ── I/O ──────────────────────────────────────────────────────────────────────
def load(path, conf):
    out = []
    if os.path.exists(path):
        for line in open(path):
            p = line.split()
            if p:
                out.append((int(float(p[0])), *map(float, p[1:5]), float(p[5]) if conf else 1.0))
    return out

def split_list(part):
    return [os.path.splitext(os.path.basename(l.strip()))[0] for l in open(f"{SPLITS}/{part}.txt") if l.strip()]

def iou(a, b):
    ax1, ay1, ax2, ay2 = a[1]-a[3]/2, a[2]-a[4]/2, a[1]+a[3]/2, a[2]+a[4]/2
    bx1, by1, bx2, by2 = b[1]-b[3]/2, b[2]-b[4]/2, b[1]+b[3]/2, b[2]+b[4]/2
    inter = max(0, min(ax2, bx2)-max(ax1, bx1)) * max(0, min(ay2, by2)-max(ay1, by1))
    u = a[3]*a[4] + b[3]*b[4] - inter
    return inter/u if u > 0 else 0

# ── matching: per class, greedy by confidence, one-to-one ────────────────────
def match(imgs, GT, PR, classes, thr_iou=0.5):
    """records[c] = list of (conf, tp, clip); ngt[c][clip] = n GT boxes"""
    rec = {c: [] for c in classes}; ngt = {c: {} for c in classes}
    for i in imgs:
        k = clip(i)
        for c in classes:
            g = [b for b in GT[i] if b[0] == c]
            p = sorted([b for b in PR[i] if b[0] == c], key=lambda b: -b[5])
            ngt[c][k] = ngt[c].get(k, 0) + len(g); used = set()
            for d in p:
                best, bj = 0, -1
                for j, gb in enumerate(g):
                    if j in used: continue
                    v = iou(d, gb)
                    if v > best: best, bj = v, j
                tp = best >= thr_iou
                if tp: used.add(bj)
                rec[c].append((d[5], tp, k))
    return rec, ngt

def prf(rec, ngt, thr, classes, clips=None):
    """micro P/R/F1; clips = optional multiset (list) of clip ids for bootstrap"""
    if clips is None:
        TP = sum(t for c in classes for s, t, _ in rec[c] if s >= thr)
        FP = sum(not t for c in classes for s, t, _ in rec[c] if s >= thr)
        G = sum(sum(ngt[c].values()) for c in classes)
    else:
        w = pd.Series(clips).value_counts().to_dict()
        TP = sum(w.get(k, 0) * t for c in classes for s, t, k in rec[c] if s >= thr)
        FP = sum(w.get(k, 0) * (not t) for c in classes for s, t, k in rec[c] if s >= thr)
        G = sum(w.get(k, 0) * n for c in classes for k, n in ngt[c].items())
    P = TP/(TP+FP) if TP+FP else 0.0; R = TP/G if G else 0.0
    return dict(TP=int(TP), FP=int(FP), FN=int(G-TP), precision=P, recall=R, f1=2*P*R/(P+R) if P+R else 0.0)

def ap(rc, n):
    if n == 0 or not rc: return 0.0
    r = sorted(rc, key=lambda x: -x[0]); tp = np.cumsum([t for _, t, _ in r]); fp = np.cumsum([not t for _, t, _ in r])
    rec_ = tp/n; prec = tp/np.maximum(tp+fp, 1e-9)
    mrec = np.r_[0, rec_, 1]; mpre = np.r_[0, prec, 0]
    for k in range(len(mpre)-2, -1, -1): mpre[k] = max(mpre[k], mpre[k+1])
    idx = np.where(mrec[1:] != mrec[:-1])[0]
    return float(np.sum((mrec[idx+1]-mrec[idx]) * mpre[idx+1]))

def bootstrap(rec, ngt, thr, classes, clips, B=2000, seed=42):
    rng = np.random.default_rng(seed); out = []
    for _ in range(B):
        m = prf(rec, ngt, thr, classes, list(rng.choice(clips, len(clips))))
        out.append((m["precision"], m["recall"], m["f1"]))
    return np.percentile(np.array(out), [2.5, 97.5], axis=0)

def species_table(rec, ngt, thr):
    rows = []
    for c in KEEP:
        r = [(s, t) for s, t, _ in rec[c] if s >= thr]; n = sum(ngt[c].values())
        tp = sum(t for _, t in r); fp = len(r)-tp
        P = tp/(tp+fp) if tp+fp else 0.0; R = tp/n if n else np.nan
        F = 2*P*R/(P+R) if n and P+R else 0.0
        ac = float(np.mean([s for s, t in r if t])) if tp else 0.0
        rows.append(dict(species=NAMES[c], NIS=NAMES[c] in NIS, n_gt=n, n_clips=sum(v > 0 for v in ngt[c].values()),
                         TP=tp, FP=fp, FN=n-tp, precision=P, recall=R, f1=F, AP50=ap(rec[c], n),
                         avg_conf_TP=ac, difficulty=ac*(1-F)))
    return pd.DataFrame(rows)

# ── figures ──────────────────────────────────────────────────────────────────
def fig3(imgs, GT, PR, thr, out):
    yt, yp = [], []
    for i in imgs:
        g = [b for b in GT[i] if b[0] in KEEP]
        p = sorted([b for b in PR[i] if b[0] in KEEP and b[5] >= thr], key=lambda b: -b[5]); used = set()
        for d in p:
            best, bj = 0, -1
            for j, gb in enumerate(g):
                if j in used: continue
                v = iou(d, gb)
                if v > best: best, bj = v, j
            if best >= 0.5: used.add(bj); yt.append(g[bj][0]); yp.append(d[0])
            else: yt.append(-1); yp.append(d[0])
        for j, gb in enumerate(g):
            if j not in used: yt.append(gb[0]); yp.append(-1)
    labs = KEEP + [-1]; ix = {c: k for k, c in enumerate(labs)}
    cm = np.zeros((len(labs), len(labs)))
    for t, p in zip(yt, yp): cm[ix[p], ix[t]] += 1
    cs = cm.sum(0, keepdims=True); cmn = np.divide(cm, cs, out=np.zeros_like(cm), where=cs > 0)
    n = cm.sum(0)[:-1].astype(int)
    pd.DataFrame(cm, index=[NAMES[c] if c >= 0 else "Background_FN" for c in labs],
                 columns=[NAMES[c] if c >= 0 else "Background_FP" for c in labs]).to_csv(f"{out}/Fig3_confusion_counts.csv")
    annot = np.where(cmn == 0, "0", np.vectorize(lambda v: f"{v:.2f}")(cmn))
    plt.rcParams.update(plt.rcParamsDefault)
    plt.figure(figsize=(17, 14))
    ax = sns.heatmap(cmn, annot=annot, fmt="", cmap="Blues", vmin=0, vmax=1, annot_kws={"size": 15},
                     xticklabels=[f"{short(NAMES[c])} ({k})" for c, k in zip(KEEP, n)] + ["Background (FP)"],
                     yticklabels=[short(NAMES[c]) for c in KEEP] + ["Background (FN)"], cbar_kws={"shrink": 0.8})
    ax.set_xlabel("Groundtruth (n boxes)", fontsize=22, fontweight="bold"); ax.set_ylabel("Predicted", fontsize=22, fontweight="bold")
    ax.set_xticklabels(ax.get_xticklabels(), fontsize=16, rotation=45, ha="right"); ax.set_yticklabels(ax.get_yticklabels(), fontsize=17, rotation=0)
    for l in ax.get_xticklabels()[:-1] + ax.get_yticklabels()[:-1]: l.set_fontstyle("italic")
    plt.tight_layout()
    for e in ("png", "pdf"): plt.savefig(f"{out}/Fig3_confusion_test.{e}", dpi=300, bbox_inches="tight")
    plt.close()

def fig4(df, out):
    d = df.sort_values("difficulty").reset_index(drop=True)
    plt.rcParams.update({"font.size": 20, "axes.labelsize": 21, "xtick.labelsize": 18, "ytick.labelsize": 20, "legend.fontsize": 20})
    x = np.arange(len(d)); w = 0.2
    fig, a1 = plt.subplots(figsize=(17, 8.5))
    a1.bar(x-w, d.precision, w, label="Precision", color="#1B2A41", edgecolor="black")
    a1.bar(x, d.recall, w, label="Recall", color="#3F6C51", edgecolor="black")
    a1.bar(x+w, d.f1, w, label="F1-score", color="#C3B530", edgecolor="black")
    a1.set_ylabel("Metrics"); a1.set_ylim(0, 1); a1.set_xticks(x)
    a1.set_xticklabels([f"{short(s, n)} ({k})" for s, n, k in zip(d.species, d.NIS, d.n_gt)], rotation=45, ha="right")
    for l, k in zip(a1.get_xticklabels(), d.n_gt):
        l.set_fontstyle("italic")
        if k < 20: l.set_color("#777777")
    a2 = a1.twinx()
    a2.plot(x, d.difficulty, color="black", marker="o", linewidth=8, markersize=15)
    a2.plot(x, d.difficulty, color="#8C2D10", marker="o", linewidth=5, markersize=12, label="Difficulty (Conf*(1-F1))")
    a2.set_ylabel("Difficulty"); a2.set_ylim(0, 1)
    fig.legend(loc="lower center", bbox_to_anchor=(0.5, -0.06), ncol=4, frameon=False)
    plt.tight_layout()
    for e in ("png", "pdf"): plt.savefig(f"{out}/Fig4_per_species_test.{e}", dpi=300, bbox_inches="tight")
    plt.close()

# ── main ─────────────────────────────────────────────────────────────────────
def main():
    ap_ = argparse.ArgumentParser()
    ap_.add_argument("--preds", required=True, help="folder with YOLO prediction .txt files (cls x y w h conf)")
    ap_.add_argument("--tag", required=True, help="name for the output folder")
    a = ap_.parse_args()
    out = os.path.join(REPO, "outputs", "detection", a.tag); os.makedirs(out, exist_ok=True)

    S = {k: split_list(k) for k in ("train", "val", "test")}
    imgs = S["val"] + S["test"]
    GT = {i: load(f"{GT_DIR}/{i}.txt", False) for i in imgs}
    PR = {i: load(f"{a.preds}/{i}.txt", True) for i in imgs}
    missing = sum(not os.path.exists(f"{a.preds}/{i}.txt") for i in imgs)
    log = {"preds": a.preds, "missing_prediction_files_val_test": missing,
           "note": "missing file = no detection >= conf on that image (YOLO writes no file)"}

    # 1. threshold on val
    rv, nv = match(S["val"], GT, PR, KEEP)
    ths = np.round(np.arange(0.05, 0.951, 0.01), 2)
    sw = pd.DataFrame([dict(threshold=t, **prf(rv, nv, t, KEEP)) for t in ths]); sw.to_csv(f"{out}/threshold_sweep_val.csv", index=False)
    b = sw.loc[sw.f1.idxmax()]; THR = float(b.threshold)
    pl = sw[sw.f1 >= b.f1 - 0.01].threshold
    log["val"] = dict(best_threshold=THR, f1=b.f1, precision=b.precision, recall=b.recall,
                      f1_plateau=[float(pl.min()), float(pl.max())],
                      mAP50=float(np.mean([ap(rv[c], sum(nv[c].values())) for c in KEEP if sum(nv[c].values())])))

    # 2. test
    rt, nt = match(S["test"], GT, PR, KEEP); clips = sorted({clip(i) for i in S["test"]})
    log["test"] = {}
    for t in sorted({THR, 0.35, 0.43, 0.60}):
        m = prf(rt, nt, t, KEEP); ci = bootstrap(rt, nt, t, KEEP, clips)
        log["test"][f"conf_{t:.2f}"] = dict(m, P_CI=list(ci[:, 0]), R_CI=list(ci[:, 1]), F1_CI=list(ci[:, 2]))
    log["test"]["mAP50"] = float(np.mean([ap(rt[c], sum(nt[c].values())) for c in KEEP if sum(nt[c].values())]))
    maps = []
    for it in np.arange(0.5, 0.951, 0.05):
        r_, n_ = match(S["test"], GT, PR, KEEP, it)
        maps.append(np.mean([ap(r_[c], sum(n_[c].values())) for c in KEEP if sum(n_[c].values())]))
    log["test"]["mAP50_95"] = float(np.mean(maps))
    for g, lab in [(True, "NIS"), (False, "native")]:
        log["test"][lab] = prf(rt, nt, THR, [c for c in KEEP if (NAMES[c] in NIS) == g])

    # 3. per species
    st = species_table(rt, nt, THR); st.to_csv(f"{out}/per_species_test.csv", index=False)
    species_table(rv, nv, THR).to_csv(f"{out}/per_species_val.csv", index=False)

    # 4. figures
    fig3(S["test"], GT, PR, THR, out); fig4(st, out)

    json.dump(log, open(f"{out}/summary.json", "w"), indent=2, default=float)
    # console summary
    print(f"\nPredictions: {a.preds}   (val/test images without a prediction file: {missing})")
    v = log["val"]
    print(f"VAL  threshold {THR:.2f}: P {v['precision']:.3f}  R {v['recall']:.3f}  F1 {v['f1']:.3f}  mAP@0.5 {v['mAP50']:.3f}"
          f"  (F1 plateau {v['f1_plateau'][0]:.2f}-{v['f1_plateau'][1]:.2f})")
    for k, m in log["test"].items():
        if k.startswith("conf_"):
            print(f"TEST {k}: P {m['precision']:.3f} [{m['P_CI'][0]:.2f},{m['P_CI'][1]:.2f}]  R {m['recall']:.3f} "
                  f"[{m['R_CI'][0]:.2f},{m['R_CI'][1]:.2f}]  F1 {m['f1']:.3f} [{m['F1_CI'][0]:.2f},{m['F1_CI'][1]:.2f}]")
    print(f"TEST mAP@0.5 {log['test']['mAP50']:.3f}   mAP@0.5:0.95 {log['test']['mAP50_95']:.3f}")
    for lab in ("NIS", "native"):
        m = log["test"][lab]; print(f"TEST {lab:6s}: P {m['precision']:.3f} R {m['recall']:.3f} F1 {m['f1']:.3f}")
    print("\nPer species (test):")
    print(st[["species", "n_gt", "n_clips", "precision", "recall", "f1", "AP50", "difficulty"]].round(2).to_string(index=False))
    print(f"\nOutputs: {out}")

if __name__ == "__main__":
    main()
