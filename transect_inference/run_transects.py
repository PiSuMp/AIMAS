"""
run_transects.py - AIMAS Revision I: run the final RT-DETRv4-L detector on the transect videos.

For every video it samples ONE FRAME PER SECOND (frame k = the frame at k seconds, k = 1, 2, ...), runs the
detector and writes YOLO-format label files (same layout as the transect labels of the original YOLOv7 pipeline):

    labels/<video name>_<k>.txt      lines: "cls x_c y_c w h conf"  (normalised, conf >= 0.05)

No file is written for a frame without detections (as YOLOv7 detect.py). The labels are collected with
python/counting/00_collect_labels.py and counted with python/counting/01_counting.py.
Confidence is kept down to 0.05 so the thresholds can be applied afterwards (revised analysis: 0.48 for the
NHeuristic counts, 0.58 for presence/absence; original submission with YOLOv7: 0.35 / 0.60).

Model loading and pre/post-processing are identical to python/detection/predict_rtv4_to_yolo.py, which produced the
validation/test predictions scored in the revision (PIL RGB -> Resize 960x960 -> ToTensor, EMA weights).

Usage (see README.txt):
    python run_transects.py --videos <folder with the transect videos> --out <output folder>
    python run_transects.py --videos ... --out ... --check      # inventory only, no detection
Re-running continues where it stopped (finished videos are listed in <out>/manifest.csv and skipped).
"""
import argparse, csv, os, sys, time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
VIDEO_EXT = (".mp4", ".mov", ".avi", ".mkv", ".m4v")

ap = argparse.ArgumentParser()
ap.add_argument("--videos", required=True, help="folder with the transect videos (searched recursively)")
ap.add_argument("--out", required=True, help="output folder (labels/, manifest.csv, run_info.txt)")
ap.add_argument("--name", choices=["file", "folder"], default="file",
                help="transect name = video file name without extension (default) or its parent folder name")
ap.add_argument("--every-s", type=float, default=1.0, help="seconds between sampled frames (published: 1)")
ap.add_argument("--conf", type=float, default=0.05)
ap.add_argument("--device", default="auto", help="auto | cuda:0 | cpu")
ap.add_argument("--check", action="store_true", help="only list videos, fps, duration and names; no detection")
ap.add_argument("--limit-s", type=float, default=0, help="debug: only the first N seconds of each video")
a = ap.parse_args()

import cv2  # noqa: E402

# ── 1. inventory ──────────────────────────────────────────────────────────────
vids = []
for root, _, files in os.walk(a.videos):
    for f in sorted(files):
        if f.lower().endswith(VIDEO_EXT) and not f.startswith("._"):
            vids.append(os.path.join(root, f))
vids.sort()
if not vids:
    sys.exit(f"No videos ({', '.join(VIDEO_EXT)}) found under {a.videos}")

rows = []
for v in vids:
    cap = cv2.VideoCapture(v)
    fps = cap.get(cv2.CAP_PROP_FPS) or 0.0
    n = int(cap.get(cv2.CAP_PROP_FRAME_COUNT) or 0)
    w, h = int(cap.get(cv2.CAP_PROP_FRAME_WIDTH)), int(cap.get(cv2.CAP_PROP_FRAME_HEIGHT))
    ok = cap.isOpened() and fps > 0
    cap.release()
    name = os.path.splitext(os.path.basename(v))[0] if a.name == "file" else os.path.basename(os.path.dirname(v))
    rows.append(dict(video=v, name=name, fps=round(fps, 3), frames=n, width=w, height=h,
                     duration_s=round(n / fps, 1) if fps else 0, readable=ok))

print(f"{len(rows)} videos under {a.videos}\n")
print(f"{'name':40s} {'fps':>7s} {'dur [s]':>8s} {'size':>11s}  file")
for r in rows:
    print(f"{r['name']:40s} {r['fps']:7.2f} {r['duration_s']:8.1f} {r['width']:5d}x{r['height']:<5d}  "
          f"{os.path.relpath(r['video'], a.videos)}{'' if r['readable'] else '   <-- CANNOT BE READ'}")

names = [r["name"] for r in rows]
dups = sorted({n for n in names if names.count(n) > 1})
bad = [r for r in rows if not r["readable"]]
short_names = [n for n in names if len(n.split("_")) < 4]
print(f"\nTotal duration {sum(r['duration_s'] for r in rows) / 3600:.1f} h -> about "
      f"{int(sum(r['duration_s'] for r in rows) / a.every_s)} frames to process")
if dups:
    print(f"\n!! {len(dups)} transect names occur more than once (e.g. {dups[:3]}). Each transect must be ONE video with a\n"
          f"   unique name. If the videos are GoPro files (GX01...) inside one folder per transect, use --name folder;\n"
          f"   if a transect is split into several GoPro chapters, join the chapters into one video before running.")
if short_names:
    print(f"\n!! {len(short_names)} names have fewer than 4 '_'-separated parts (e.g. {short_names[:3]}). The published\n"
          f"   counting script groups files by the first 4 parts (e.g. transect_20241031_AM_GP1); check the names.")
if bad:
    print(f"\n!! {len(bad)} videos cannot be read by OpenCV (codec?).")
if a.check:
    sys.exit(0)
if dups or bad:
    sys.exit("\nStopped: fix the problems above first (nothing was written).")

# ── 2. model (aimas_model.py = identical to predict_rtv4_to_yolo.py) ─────────
import torch  # noqa: E402
from PIL import Image  # noqa: E402
from aimas_model import load_model, detect, WEIGHTS, CFG  # noqa: E402

net, tf, dev = load_model(a.device)
print(f"\nModel loaded ({os.path.basename(WEIGHTS)}) on {dev}"
      + (f" ({torch.cuda.get_device_name(0)})" if dev.startswith("cuda") else "  -- no GPU: this will be slow"))

# ── 3. run ────────────────────────────────────────────────────────────────────
lab_dir = os.path.join(a.out, "labels"); os.makedirs(lab_dir, exist_ok=True)
man_path = os.path.join(a.out, "manifest.csv")
done = set()
if os.path.exists(man_path):
    done = {r["video"] for r in csv.DictReader(open(man_path, newline="", encoding="utf-8"))}
new_man = not os.path.exists(man_path)
man = open(man_path, "a", newline="", encoding="utf-8")
mw = csv.DictWriter(man, fieldnames=["video", "name", "fps", "frames", "step", "sampled", "frames_with_det",
                                     "detections", "seconds"])
if new_man:
    mw.writeheader()
with open(os.path.join(a.out, "run_info.txt"), "w", encoding="utf-8") as f:
    f.write(f"started {time.strftime('%Y-%m-%d %H:%M')}\nweights {WEIGHTS}\nconfig {CFG}\ndevice {dev}\n"
            f"size 960  conf >= {a.conf}  every {a.every_s} s  name from {a.name}\nvideos {a.videos}\n")

t_all = time.time()
for vi, r in enumerate(rows, 1):
    if r["video"] in done:
        print(f"[{vi}/{len(rows)}] {r['name']}: already done, skipped"); continue
    t0 = time.time()
    step = max(1, int(round(r["fps"] * a.every_s)))        # 60 fps -> every 60th frame
    cap = cv2.VideoCapture(r["video"])
    i, k, n_img, n_det = 0, 0, 0, 0                         # i = 0-based frame index
    while True:
        if (i + 1) % step:                                  # not a sampled frame: grab without decoding to RGB
            if not cap.grab():
                break
            i += 1; continue
        ok, fr = cap.read()                                 # frame number i+1 = step*k  -> second k
        if not ok:
            break
        k = (i + 1) // step; i += 1
        if a.limit_s and k > a.limit_s:
            break
        lines = detect(net, tf, dev, Image.fromarray(cv2.cvtColor(fr, cv2.COLOR_BGR2RGB)), a.conf)
        if lines:
            open(os.path.join(lab_dir, f"{r['name']}_{k}.txt"), "w").write("\n".join(lines) + "\n")
            n_img += 1; n_det += len(lines)
        if k % 60 == 0:
            el = time.time() - t0
            print(f"\r[{vi}/{len(rows)}] {r['name']}: {k}/{int(r['duration_s'] / a.every_s)} frames "
                  f"({k / el:.1f} frames/s)", end="", flush=True)
    cap.release()
    sec = time.time() - t0
    print(f"\r[{vi}/{len(rows)}] {r['name']}: {k} frames, {n_img} with detections, {n_det} boxes, {sec / 60:.1f} min"
          + " " * 20)
    mw.writerow(dict(video=r["video"], name=r["name"], fps=r["fps"], frames=r["frames"], step=step, sampled=k,
                     frames_with_det=n_img, detections=n_det, seconds=round(sec)))
    man.flush()
man.close()
print(f"\nAll done in {(time.time() - t_all) / 3600:.1f} h. Labels: {lab_dir}\nManifest: {man_path}")
