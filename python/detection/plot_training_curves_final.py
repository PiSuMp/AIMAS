"""
plot_training_curves_final.py - manuscript/supplement figure: validation mAP per epoch for the two
best Revision I runs, YOLOv7 (DeepFish init, unfrozen, run A) vs RT-DETRv4-L (COCO init, run D).

  YOLOv7   : <run>/results.txt (YOLOv7's own val, all 29 classes; col 10 = mAP@0.5, col 11 = mAP@0.5:0.95)
  RT-DETRv4: <run>/log.txt     (COCO evaluator on val; test_coco_eval_bbox[0] = mAP@0.5:0.95, [1] = mAP@0.5)

Dot = epoch whose weights were used (YOLOv7 best.pt: max 0.1*mAP50+0.9*mAP50-95; RT-DETRv4 best_stg2.pth:
max mAP50-95 in stage 2, epochs 131-150). Same validation clips, two different evaluators -> say so in the caption. The model comparison itself
is eval_retrained.py (17 study classes, identical code for both models).

Logs: data/training_logs/DeepFish_unfrozen/results.txt, data/training_logs/RTDETRv4_L/log.txt

    python python/detection/plot_training_curves_final.py   (Supplementary Fig. S2)

RT-DETRv4 was trained for 140 epochs, then extended to 150 (run *_ext150, resumed from best_stg2 = epoch 133
weights, schedule identical up to epoch 130). data/training_logs/RTDETRv4_L/log.txt is the combined log: the
original run up to epoch 133 followed by the extension (epochs 134-150); the original run's epochs 134-140 are
superseded and not included. Epochs are 0-based in the log (epoch 0 = first epoch).

Output: outputs/figures/training_curves_YOLOv7unfrozen_vs_RTDETRv4.png / .pdf (174 mm wide = full page width)
"""
import json, os
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
R = os.environ.get("AIMAS_RUNS", "")          # training machine (optional); otherwise the logs in data/training_logs/ are used
LOCAL = os.path.join(REPO, "data", "training_logs")
OUT = os.path.join(REPO, "outputs", "figures"); os.makedirs(OUT, exist_ok=True)

# colours as in training_curves_val.png (colour follows the run); both < 3:1 on white -> lines are direct-labelled
RUNS = [  # label, kind, share path, local fallback, colour, planned epochs
    ("YOLOv7 (DeepFish init)", "yolo",
     rf"{R}\aimas_runs\AIMAS_revision_DeepFish_unfrozen", os.path.join(LOCAL, "DeepFish_unfrozen"), "#f2a600", 150),
    ("RT-DETRv4-L (COCO init)", "rtv4",
     os.path.join(LOCAL, "RTDETRv4_L"), os.path.join(LOCAL, "RTDETRv4_L"), "#00b894", 150),
]
SHORT = {"yolo": "YOLOv7", "rtv4": "RT-DETRv4-L"}


def read(kind, *dirs):
    if isinstance(dirs[0], list):  # original + extension log of one run: extension replaces from its first epoch
        parts = [read(kind, *pair) for pair in dirs[0]]
        if any(x is None for x in parts):
            return None
        (e0, a0, b0), (e1, a1, b1) = parts
        k = [i for i, e in enumerate(e0) if e < e1[0]]
        return [e0[i] for i in k] + e1, [a0[i] for i in k] + a1, [b0[i] for i in k] + b1
    fn = "results.txt" if kind == "yolo" else "log.txt"
    f = next((os.path.join(d, fn) for d in dirs if os.path.exists(os.path.join(d, fn))), None)
    if f is None:
        return None
    ep, m50, m5095 = [], [], []
    if kind == "yolo":
        for line in open(f):
            p = line.split()
            if len(p) > 11:
                ep.append(int(p[0].split("/")[0]) + 1); m50.append(float(p[10])); m5095.append(float(p[11]))
    else:
        last = {}  # a resumed run re-logs some epochs -> keep the latest entry per epoch
        for line in open(f):
            line = line.strip()
            if not line:
                continue
            d = json.loads(line); c = d.get("test_coco_eval_bbox")
            if c:
                last[int(d["epoch"])] = c
        for e in sorted(last):
            ep.append(e + 1); m5095.append(last[e][0]); m50.append(last[e][1])
    print(f"read {f}")
    return (ep, m50, m5095) if ep else None


data = [(lab, kind, read(kind, path, loc), col, tot) for lab, kind, path, loc, col, tot in RUNS]
missing = [lab for lab, _, d, _, _ in data if d is None]
if missing:
    raise SystemExit(f"Log not found for: {missing}. SLUKLABMOD1 offline? Copy the logs to {LOCAL} (see docstring).")

INK, INK2, GRID = "#191919", "#5c5c5c", "#e6e6e6"
plt.rcParams.update({
    "font.family": "sans-serif", "font.sans-serif": ["Arial", "Helvetica", "DejaVu Sans"],
    "font.size": 8, "axes.edgecolor": INK2, "axes.labelcolor": INK, "axes.linewidth": 0.6,
    "xtick.color": INK2, "ytick.color": INK2, "xtick.labelcolor": INK2, "ytick.labelcolor": INK2,
    "xtick.major.width": 0.6, "ytick.major.width": 0.6,
    "axes.spines.top": False, "axes.spines.right": False, "pdf.fonttype": 42,
})
MM = 1 / 25.4
fig, axes = plt.subplots(1, 2, figsize=(174 * MM, 72 * MM), sharex=True)
xmax = max(tot for *_, tot in data)

RTV4_STOP = 130  # config stop_epoch: from epoch 131 on, stage 2 (no strong augmentation, restarts from best_stg1)


def selected(kind, d):
    """index of the epoch whose weights were used for predictions"""
    ep, m50, m95 = d
    if kind == "yolo":  # best.pt = max YOLOv7 fitness 0.1*mAP50 + 0.9*mAP50-95
        return max(range(len(ep)), key=lambda i: 0.1 * m50[i] + 0.9 * m95[i])
    idx = [i for i in range(len(ep)) if ep[i] > RTV4_STOP]  # best_stg2.pth = max mAP50-95 in stage 2
    return max(idx, key=m95.__getitem__)


for ax, (k, ylab, tag) in zip(axes, ((1, "Validation mAP@0.5", "(a)"), (2, "Validation mAP@0.5:0.95", "(b)"))):
    ylo, yhi = 0, max(max(d[k]) for _, _, d, _, _ in data) * 1.18
    ax.axvspan(RTV4_STOP + 0.5, xmax, color="#f2f2f2", lw=0, zorder=0)
    ax.text((RTV4_STOP + 0.5 + xmax) / 2, yhi * 0.04, "RT-DETRv4 stage 2", fontsize=6.5, color=INK2,
            va="bottom", ha="center", rotation=90)
    ends, tops = [], []
    for lab, kind, d, col, tot in data:
        ep, y = d[0], d[k]
        if ep[-1] < tot:  # run ended early - say so in the legend, not silently
            lab = f"{lab}; {ep[-1]} of {tot} epochs"
        ax.plot(ep, y, color=col, lw=1.4, label=lab, solid_capstyle="round", zorder=2)
        b = selected(kind, d)
        ax.plot(ep[b], y[b], "o", ms=5, color=col, mec="white", mew=1.2, zorder=4)
        tops.append((max(y), ep[b], y[b]))
        ends.append([y[-1], ep[-1], SHORT[kind], col])
    # value labels: upper curve's label above its dot, lower curve's label below its dot (free space)
    tops.sort()
    for j, (_, xb, yb) in enumerate(tops):
        upper = j == len(tops) - 1
        ax.annotate(f"{yb:.3f} (epoch {xb})", (xb, yb), textcoords="offset points",
                    xytext=(-4, 8) if upper else (4, -26), ha="right" if upper else "left", va="center", fontsize=7, color=INK,
                    zorder=5, arrowprops=None if upper else dict(arrowstyle="-", color=INK2, lw=0.5,
                                                                   shrinkA=0, shrinkB=3))
    # direct labels at the line ends, nudged apart if they would overlap
    ends.sort()
    gap = 0.06 * (yhi - ylo)
    for i in range(1, len(ends)):
        if ends[i][0] - ends[i - 1][0] < gap:
            ends[i][0] = ends[i - 1][0] + gap
    for yl, xe, name, col in ends:
        ax.annotate(name, (xe, yl), xytext=(xmax + 3, yl), textcoords="data", fontsize=7.5, color=INK,
                    va="center", annotation_clip=False)
    ax.set_ylim(ylo, yhi)
    ax.set_xlim(0, xmax)
    ax.set_xlabel("Epoch"); ax.set_ylabel(ylab)
    ax.grid(axis="y", color=GRID, lw=0.6); ax.set_axisbelow(True)
    ax.text(-0.13, 1.04, tag, transform=ax.transAxes, fontsize=9, fontweight="bold", color=INK)

h, l = axes[0].get_legend_handles_labels()
fig.legend(h[::-1], l[::-1], loc="upper center", ncol=2, frameon=False, fontsize=7.5, bbox_to_anchor=(0.5, 1.0),
           handlelength=2.2)
plt.tight_layout(rect=(0, 0, 1, 0.92), w_pad=2.5)
base = os.path.join(OUT, "training_curves_YOLOv7unfrozen_vs_RTDETRv4")
for e in ("png", "pdf"):
    plt.savefig(f"{base}.{e}", dpi=600 if e == "png" else None, bbox_inches="tight", facecolor="white")
for lab, kind, d, _, tot in data:
    b = selected(kind, d)
    print(f"{lab:45s} {d[0][-1]}/{tot} epochs | weights used: epoch {d[0][b]}, mAP50 {d[1][b]:.3f}, "
          f"mAP50-95 {d[2][b]:.3f} | max mAP50 {max(d[1]):.3f}, max mAP50-95 {max(d[2]):.3f}")
print("->", base + ".png")
