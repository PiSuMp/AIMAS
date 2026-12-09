"""
01_counting.py - AIMAS Revision I: the published transect counting pipeline, run on one label table.

Reproduces, step by step and with the same rules, the three published scripts
(10_Process_Detections/):
  A  02_Abundance_Counts/calculate_bounding_boxes_predictions.py
       per class: number of boxes with conf >= THR_COUNT in every 1-s frame of every video
       (missing label files = 0, frame index = number at the end of the label file name)
       -> <out>/bounding_boxes/class_<k>.csv
  B  02_Abundance_Counts/1_NHeuristic_Thresholding.ipynb  (code copied verbatim; nFrames = 13)
       -> <out>/nheuristic_combined_all_classes.csv
  C  01_Presence_Absence/concatenate_labels.py + condenseDetections.R
       per video and class: number of boxes (published) or of distinct frames (revision, "frames") with conf >= THR_PA
       -> <out>/condensedVideoCount.csv   (space-separated, quoted header, as write.table)

Column names are those of the published data files, so the published R scripts run unchanged.

    python 01_counting.py <label table from 00_collect_labels.py (.txt or .txt.gz)> <out dir> <THR_COUNT> <THR_PA> [boxes|frames] [published|fixed]

  Manuscript (Revision I):  python python/counting/01_counting.py data/transect_detections_RTDETRv4.txt.gz outputs/counting 0.48 0.58 frames fixed

NH_MODE "fixed" (revision) corrects two bugs of the published notebook, otherwise identical:
  1. iloc[3:] skipped the name row AND frames 1-2 of every video -> iloc[1:] (only the name row)
  2. a sighting still open at the end of a video was never closed (dropped) -> closed at the last frame,
     with the same rule as during the video (counted if detected in >= 2 frames)
"""
import os, re, sys, csv, gzip
from collections import defaultdict
import numpy as np
import pandas as pd

table, out, THR_COUNT, THR_PA = sys.argv[1], sys.argv[2], float(sys.argv[3]), float(sys.argv[4])
PA_UNIT = sys.argv[5] if len(sys.argv) > 5 else "boxes"          # boxes (published) | frames (revision)
NH_MODE = sys.argv[6] if len(sys.argv) > 6 else "published"      # published | fixed (revision, see step B)
assert NH_MODE in ("published", "fixed")
assert PA_UNIT in ("boxes", "frames")
os.makedirs(os.path.join(out, "bounding_boxes"), exist_ok=True)

# class names: order of the model's 29 classes; spelling as in the published data files
NH_NAMES = ["Pteragogus_trispilus", "Chromis_chromis", "Fistularia_commersonii", "Siganus_rivulatus",
            "Pterois_miles", "Thalassoma_pavo", "Sparisoma_cretense", "Cheilodipterus_novemstriatus",
            "Parupeneus_forsskali", "Torquigener_flavimaculosus", "Signaus_luridus", "Sargocentron_rubrum",
            "Pempheris_rhomboidea", "Stephanolepis_diaspros", "Vanderhostia_mertensi", "Scarus_ghobban",
            "Serranus_scriba", "Oblada_melanura", "Diplodus_sargus", "Lagocephalus_suezensis",
            "Epinephelus_costea", "Diplodus_vulgaris", "Epinephelus_marginatus", "Coris_julis",
            "Pagrus_pagrus", "Sparisoma_cretense_juvenile", "Xyrichthys_nocavula", "Caranx_crysos",
            "Cryptocentrus_steinhardti"]                       # = header of nheuristic_combined_all_classes.csv
PA_NAMES = [n.replace("Signaus_luridus", "Siganus_luridus").replace("Epinephelus_costea", "Epinephelus_costae")
            for n in NH_NAMES]                                 # = header of condensedVideoCount.csv
num_classes = len(NH_NAMES)

# ── read the label table ──────────────────────────────────────────────────────
rows = []
for line in (gzip.open(table, 'rt') if table.endswith('.gz') else open(table)):
    p = line.split()
    rows.append((p[0], int(p[1]), float(p[6])))
print(f"{len(rows)} boxes from {len(set(r[0] for r in rows))} label files")


def extract_number(file_name):                                 # as published
    m = re.search(r'(\d+)\.txt$', file_name)
    return int(m.group(1)) if m else None


def extract_videoname(file_name):                              # as published
    parts = file_name.split('_')
    return '_'.join(parts[:4]) if len(parts) >= 3 else parts[0]


def natural_sort_key(s):                                       # as published
    return [int(part) if part.isdigit() else part for part in re.split(r'(\d+)', s)]


# ── A: bounding-box counts per frame ─────────────────────────────────────────
# Published loop: label files in natural order; per video, frames 1..(last label file) with 0 for frames
# without a label file; value = number of boxes of class k with conf >= threshold in that file.
files = sorted({r[0] for r in rows}, key=natural_sort_key)
count = defaultdict(int)                                       # (file, class) -> n boxes >= THR_COUNT
for f, c, s in rows:
    if s >= THR_COUNT:
        count[(f, c)] += 1
videos = []                                                    # in order of first appearance
frames_of = defaultdict(list)
for f in files:
    v = extract_videoname(f)
    if v not in frames_of:
        videos.append(v)
    frames_of[v].append((extract_number(f), f))

for k in range(num_classes):
    series = {}
    for v in videos:
        s = []
        for fr, f in frames_of[v]:
            while fr > len(s) + 1:
                s.append(0)
            s.append(count.get((f, k), 0))
        series[v] = s
    L = max(len(s) for s in series.values())
    with open(os.path.join(out, "bounding_boxes", f"class_{k}.csv"), "w", newline="") as fh:
        w = csv.writer(fh)
        w.writerow(["videoname"] + [f"frame_{i}" for i in range(1, L + 1)])
        for v, s in series.items():
            w.writerow([v] + s + [None] * (L - len(s)))
print(f"A done: bounding_boxes/class_0..{num_classes-1}.csv (conf >= {THR_COUNT})")

# ── B: NHeuristic (published notebook cell, verbatim except paths/names) ────────
threshold = 0
nFrames = 13
class_names = NH_NAMES
final_df = pd.DataFrame()

for currentClass in range(num_classes):
    class_name = class_names[currentClass]
    filePath = os.path.join(out, "bounding_boxes", f"class_{currentClass}.csv")

    try:
        currentCSV = pd.read_csv(filePath)
    except FileNotFoundError:
        print(f"File not found for class {currentClass}, skipping...")
        continue

    currentCSV_transformed = currentCSV.T
    sequences = currentCSV_transformed.iloc[3 if NH_MODE == "published" else 1:, :]
    sequences.fillna(0, inplace=True)

    # Process each column
    sums_dict = {}
    for col in sequences.columns:
        sums_list = []
        above_threshold = False
        counter = 0
        counterFP = 0

        for i, (index, row) in enumerate(sequences.iterrows()):
            value = row[col]

            if value > threshold and not above_threshold:
                above_threshold = True
                start_index = index
                counter = 0
                counterFP += 1
            elif value > threshold and above_threshold:
                counterFP += 1
            elif value <= threshold and above_threshold and counter <= nFrames:
                counter += 1
            elif value <= threshold and above_threshold and counter >= nFrames and counterFP >= 2:
                above_threshold = False
                end_index = index
                subset = currentCSV_transformed.loc[start_index:end_index, col]
                highest_value = subset.max() if not subset.empty else 0
                sums_list.append(highest_value)
                counter = 0
                counterFP = 0
            elif value <= threshold and above_threshold and counter >= nFrames and counterFP <= 1:
                above_threshold = False
                counter = 0
                counterFP = 0

        if NH_MODE == "fixed" and above_threshold and counterFP >= 2:   # close a sighting open at the end
            subset = currentCSV_transformed.loc[start_index:, col]
            highest_value = subset.max() if not subset.empty else 0
            sums_list.append(highest_value)

        sums_dict[col] = sums_list

    resultList = list(sums_dict.values())
    sum_per_element = [sum(sublist) for sublist in resultList if resultList]

    class_df = pd.DataFrame({
        'videoname': currentCSV['videoname'],
        class_name: sum_per_element
    })

    if final_df.empty:
        final_df = class_df
    else:
        final_df = pd.merge(final_df, class_df, on='videoname', how='outer')

final_df.fillna(0, inplace=True)
final_df.to_csv(os.path.join(out, "nheuristic_combined_all_classes.csv"), index=False)
print(f"B done: nheuristic_combined_all_classes.csv ({len(final_df)} videos, nFrames = {nFrames}, NHeuristic {NH_MODE})")

# ── C: presence/absence counts (concatenate_labels.py + condenseDetections.R) ──
# condenseDetections.R: keep boxes with conf >= threshold, video = label file name without "_<k>.txt",
# count boxes per class and video; only videos with at least one kept box get a row; all classes as columns.
# PA_UNIT "boxes" (published): value = number of boxes; "frames" (revision): value = number of distinct
# frames with >= 1 box. The R scripts set values <= 1 to 0, so "frames" means: present if seen in >= 2 frames.
pa = defaultdict(lambda: np.zeros(num_classes, int))
seen = set()
for f, c, s in rows:
    if s >= THR_PA and 0 <= c < num_classes:
        if PA_UNIT == "frames":
            if (f, c) in seen:
                continue
            seen.add((f, c))
        pa[re.sub(r'(_\d+)?\.txt$', '', f)][c] += 1
with open(os.path.join(out, "condensedVideoCount.csv"), "w", newline="") as fh:
    fh.write(" ".join(f'"{n}"' for n in ["file"] + PA_NAMES) + "\n")
    for v in sorted(pa, key=natural_sort_key):
        fh.write(f'"{v}" ' + " ".join(str(x) for x in pa[v]) + "\n")
print(f"C done: condensedVideoCount.csv ({len(pa)} videos, conf >= {THR_PA}, counting {PA_UNIT})")
