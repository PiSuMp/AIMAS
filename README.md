# Artificial Intelligence for the Detection and Identification of Non-Indigenous Fish Species in the Mediterranean Sea

> Code and data for *Artificial Intelligence for the Detection and Identification of Non-Indigenous Fish Species in the Mediterranean Sea* (Ecological Informatics, Revision I).

---

## Overview

This repository contains the complete pipeline used in the revised manuscript:

1. **Detector**: training configuration, clip-level data split, evaluation on the validation and test clips (RT-DETRv4-L, final model; YOLOv7 for comparison).
2. **Transect inference**: running the final model on the 86 standardised transect videos (1 frame per second).
3. **Counting**: NHeuristic abundance counts and presence/absence per transect.
4. **Ecological comparison**: AI vs. manual counts for presence/absence, frequency of occurrence (FOO), Shannon diversity, NIS percentage and assemblage structure (NMDS), with agreement statistics.

The 86 transects were never annotated and were not used for training, model selection or threshold selection. All thresholds were chosen on the validation clips.

### Dataset and weights on Zenodo

| What | Where |
|------|-------|
| Annotated dataset (4,066 JPEG images, 17,160 boxes, 29 classes, YOLO format), split lists and RT-DETRv4-L weights (`aimas_rtdetrv4_l_960_best_stg2_ema.pth`, 127 MB, md5 `92186e8ab98588313cd92125044d3379`), all in `aimas_dataset_weights.zip` | Zenodo, https://doi.org/10.5281/zenodo.23685136 |

Everything else needed to reproduce the manuscript numbers (transect detections, counts, manual counts, predictions on the validation/test images, training logs) is in this repository.

---

## Changes compared to version 1 (original submission)

| Change | Where |
|--------|-------|
| New train/validation/test split at the level of video clips (98 / 21 / 27 clips) | `data/splits/`, `python/detection/make_split.py` |
| Final detector RT-DETRv4-L (chosen over YOLOv7 on the validation clips) | `configs/`, `python/detection/` |
| Thresholds chosen on the validation clips: 0.48 (counting, test metrics), 0.58 + detected in ≥ 2 frames (presence/absence) | `python/detection/eval_retrained.py`, `pa_threshold_val.py` |
| Two bug fixes in the NHeuristic counting step (frames 1–2 of each video were skipped; a sighting still open at the end of a video was not counted) | `python/counting/01_counting.py` (`fixed` mode) |
| All 17 study species in every indicator (FOO, presence/absence, Shannon, NIS %, NMDS) | `R/01_…R`, `R/04_…R` |
| Agreement statistics: paired differences with 95% CI, Bland–Altman limits of agreement, Lin's CCC, ICC, binomial GLMM, residual diagnostics | `R/04_agreement_statistics.R` |
| Corrected presence/absence tallies (full species × transect grid) | `R/04_agreement_statistics.R` |
| NMDS, PERMDISP, PERMANOVA and Mantel test | `R/06_NMDS.R` |

The three R scripts `R/01_` to `R/03_` are the scripts of version 1. Lines changed for the revision are marked with `# revision`.

---

## Repository Structure

```
AIMAS-main/
│
├── data/
│   ├── transectData.xlsx                      # Manual counts of the 86 transects (reference)
│   ├── transect_detections_RTDETRv4.txt.gz    # All RT-DETRv4 detections on the transect frames (conf ≥ 0.05)
│   ├── nheuristic_combined_all_classes.csv    # AI abundance per transect (NHeuristic, conf ≥ 0.48)
│   ├── condensedVideoCount.csv                # AI presence per transect (frames with conf ≥ 0.58)
│   ├── splits/                                # train/val/test lists, clips per partition, class names
│   ├── predictions/                           # Predictions on all annotated images (val/test evaluation)
│   └── training_logs/                         # Validation curves of the two detectors
│
├── configs/
│   ├── rtdetrv4/                              # RT-DETRv4-L training configuration (final model)
│   └── yolov7/                                # YOLOv7 configuration (comparison model)
│
├── transect_inference/                        # Stand-alone package: run the model on transect videos
│
├── python/
│   ├── detection/                             # Split, evaluation, thresholds, Fig. 3, Fig. 4, Fig. S2, Fig. S3
│   ├── counting/                              # Detections → NHeuristic counts and presence/absence
│   └── figures/                               # NIS percentage (Fig. 6 data), NMDS plot (Fig. 9)
│
├── R/
│   ├── 01_presence_absence_analysis.R         # Presence/absence tiles, FOO (Fig. 5, Fig. S5)
│   ├── 02_shannon_diversity_analysis.R        # Shannon diversity (Fig. 8)
│   ├── 03_NIS_percentage_analysis.R           # NIS percentage, site comparison, LMM (Fig. 7)
│   ├── 04_agreement_statistics.R              # Agreement statistics, GLMM, residuals (Fig. S4, S6, Table S2)
│   ├── 05_NIS_percentage_labelled.R           # Fig. 6
│   └── 06_NMDS.R                              # NMDS, PERMDISP, PERMANOVA, Mantel (Fig. 9)
│
└── outputs/                                   # All figures, tables and logs (created by the scripts)
```

---

## Data Description

### `data/transectData.xlsx`
Manual fish counts of the 86 transect videos by one experienced observer.

- **Rows**: transect videos (`Videoname`, e.g. `transect_20241031_AM_GP1`)
- **Columns 1–17**: metadata (video name, site, diver/camera ID, substrate cover, etc.)
- **Columns 18+**: number of individuals per species (space-separated names)

### `data/transect_detections_RTDETRv4.txt.gz`
All detections of the final model on the transect frames (1 frame per second, confidence ≥ 0.05), one line per box:
`<label file> <class> <x_center> <y_center> <width> <height> <confidence>`. The label file name contains the video name and the frame number.

### `data/nheuristic_combined_all_classes.csv` and `data/condensedVideoCount.csv`
Output of `python/counting/01_counting.py` (identical to `outputs/counting/`):

- `nheuristic_combined_all_classes.csv`: abundance per species and transect (NHeuristic, Bürgi et al. 2026, nFrames = 13, conf ≥ 0.48)
- `condensedVideoCount.csv`: number of frames in which a species was detected with conf ≥ 0.58. A species is present when this number is ≥ 2.

### `data/splits/`
- `train.txt`, `val.txt`, `test.txt`: image lists of the clip-level split (identical to the lists on Zenodo)
- `split_clips.csv`: partition of every clip, with the number of boxes per class
- `split_summary.csv`: images and boxes per partition and class (Supplementary Table S1)
- `class_names.txt`: class index → name (`*` = non-indigenous)

### `data/predictions/`
Predictions (YOLO format with confidence, conf ≥ 0.05) of RT-DETRv4-L and YOLOv7 on all annotated images. Unzip both archives in this folder before running the detection scripts.

---

## Species Notes

### Study species
17 species are analysed (9 NIS, 8 native). The model was trained on 29 classes; the other 12 classes stay in the training data but are not evaluated.

| NIS | Native |
|-----|--------|
| *Fistularia commersonii*, *Parupeneus forsskali*, *Pempheris rhomboidea*, *Pterois miles*, *Sargocentron rubrum*, *Siganus luridus*, *Siganus rivulatus*, *Stephanolepis diaspros*, *Torquigener hypselogeneion* | *Chromis chromis*, *Diplodus sargus*, *Diplodus vulgaris*, *Epinephelus costae*, *Epinephelus marginatus*, *Oblada melanura*, *Pagrus pagrus*, *Sparisoma cretense* |

### Excluded species
The following classes are not used in the ecological analyses: *Coris julis*, *Thalassoma pavo*, *Serranus scriba*, *Caranx crysos*, *Scarus ghobban*, *Cryptocentrus steinhardti*, *Pteragogus trispilus*, *Cheilodipterus novemstriatus*, *Vanderhorstia mertensi*, *Lagocephalus suezensis*, *Xyrichthys novacula*, juvenile *Sparisoma cretense*.

---

## Running the Analysis

### Prerequisites

R (4.4) packages:

```r
install.packages(c(
  "tidyr", "ggplot2", "reshape2", "tibble", "dplyr", "cowplot",
  "readxl", "stringr", "ggtext", "vegan", "tidyverse",
  "lme4", "lmerTest", "e1071", "emmeans", "irr", "lubridate", "rstudioapi"
))
```

Python (3.10+): `numpy pandas scipy matplotlib seaborn openpyxl`

### A. Ecological comparison (transects), no GPU needed

Run from the project root:

```
python python/counting/01_counting.py data/transect_detections_RTDETRv4.txt.gz outputs/counting 0.48 0.58 frames fixed
```
→ re-creates the two count files in `data/` (byte-identical).

The R scripts `01_` to `03_` can be opened in RStudio as before (they set the working directory to the project root automatically) or run from the command line:

```
set AIMAS_SCRIPT_DIR=<full path>/R
Rscript -e "source('R/01_presence_absence_analysis.R')"
Rscript -e "source('R/02_shannon_diversity_analysis.R')"
Rscript -e "source('R/03_NIS_percentage_analysis.R')"
Rscript R/04_agreement_statistics.R
python  python/figures/nis_percentage.py .
Rscript R/05_NIS_percentage_labelled.R
Rscript R/06_NMDS.R data outputs/nmds study17
python  python/figures/fig9_nmds_plot.py outputs/nmds
```

### B. Detector evaluation, no GPU needed

Download `aimas_dataset_weights.zip` from Zenodo, unzip it, and point `AIMAS_DATASET` to the unzipped folder (it contains `labels/`). Unzip the two archives in `data/predictions/`.

```
set AIMAS_DATASET=<path to the Zenodo dataset>
python python/detection/eval_retrained.py --preds data/predictions/RTDETRv4_L --tag RTDETRv4_L
python python/detection/eval_retrained.py --preds data/predictions/YOLOv7_DeepFish_unfrozen --tag DeepFish_unfrozen
python python/detection/fig4_difficulty_all.py --preds data/predictions/RTDETRv4_L --tag RTDETRv4_L
python python/detection/fig4_final.py
python python/detection/pa_threshold_val.py
python python/detection/figS3_thresholds.py
python python/detection/plot_training_curves_final.py
python python/detection/compare_models.py
```

### C. Training and inference (GPU)

- **RT-DETRv4-L** (final model): RT-DETRv4 repository (Liao et al. 2025) with the configuration in `configs/rtdetrv4/`, initialised with the COCO weights `rtdetrv4_l_coco.pth`:
  ```
  python train.py -c configs/fish/aimas_rtv4_l_960_run1_rtv4_l.yml --use-amp --seed=42 -t rtdetrv4_l_coco.pth
  ```
  The run was extended to 150 epochs with `aimas_rtv4_l_960_run1_ext150_rtv4_l.yml` (resumed from the epoch-133 checkpoint; the extension did not improve the validation mAP, so the epoch-133 weights were kept). Paths in the `.yml` files are those of the training machine and must be adapted.
- **YOLOv7** (comparison): `configs/yolov7/03d_train_deepfish_unfrozen.bat` (DeepFish/OzFish initialisation, all layers trainable, 150 epochs).
- **Predictions on the annotated images**: `python/detection/predict_rtv4_to_yolo.py --size 960 --conf 0.05`.
- **Transect videos**: `transect_inference/` (see its `README.txt`). Put the weights from Zenodo in `transect_inference/weights/`. On a laptop RTX 5060 the 86 transects took 3.4 h, including frame extraction. The transect videos of this study are not public; their detections are in `data/transect_detections_RTDETRv4.txt.gz`, which is the starting point for reproducing all transect results (section A).

---

## Where each result comes from

| Manuscript | Script | Output |
|------------|--------|--------|
| Table S1 | `python/detection/make_split.py` | `data/splits/split_summary.csv` |
| Fig. 3, test metrics (Section 3.1.1) | `eval_retrained.py` | `outputs/detection/RTDETRv4_L/` (`summary.json`, `Fig3_confusion_test`) |
| Fig. 4, difficulty index | `fig4_difficulty_all.py`, `fig4_final.py` | `outputs/detection/RTDETRv4_L/per_species_test_Dall.csv`, `outputs/figures/Fig4` |
| Model comparison (Section 2.2) | `eval_retrained.py` (both tags), `compare_models.py` | `outputs/detection/` |
| Fig. S2 | `plot_training_curves_final.py` | `outputs/figures/training_curves_…` |
| Fig. S3, thresholds | `eval_retrained.py`, `pa_threshold_val.py`, `figS3_thresholds.py` | `outputs/figures/FigS3_thresholds` |
| Fig. 5, FOO | `R/01_presence_absence_analysis.R` | `outputs/FOO_combined.pdf`, `outputs/agreement/FOO_per_species.csv` |
| Fig. S5, Table S2, presence/absence | `R/01_…R`, `R/04_agreement_statistics.R` | `outputs/presence_absence_combined.pdf`, `outputs/agreement/presence_absence_metrics_corrected.csv` |
| Fig. 6, NIS percentage per transect | `python/figures/nis_percentage.py`, `R/05_…R` | `outputs/nis_percentage/` |
| Fig. 7, NIS percentage per site, LMM | `R/03_NIS_percentage_analysis.R`, `R/04_…R` | `outputs/NIS_by_site.pdf`, `outputs/agreement/` |
| Fig. 8, Shannon diversity | `R/02_shannon_diversity_analysis.R` | `outputs/shannon_filtered_overall.pdf` |
| Agreement statistics, GLMM, Fig. S4, Fig. S6 | `R/04_agreement_statistics.R` | `outputs/agreement/` |
| Fig. 9, NMDS, PERMDISP, PERMANOVA, Mantel | `R/06_NMDS.R`, `fig9_nmds_plot.py` | `outputs/nmds/` |

---

## Notes

- Clip `GX010937` (one image, `GX010937_Pterois_miles_1`) was dropped from the dataset because its image file was lost; only its label file remained. The split in `data/splits/` and the Zenodo dataset therefore contain 146 clips and 4,066 images, as reported in the manuscript. `make_split.py` was run while this label file was still present, so re-running it on the Zenodo labels does not give exactly the same random split; use the lists in `data/splits/`.
- The header of `R/02_shannon_diversity_analysis.R` still names the version-1 input `condensedVideoCount_0.6.csv`; the script reads `data/condensedVideoCount.csv`. The thresholds (0.48 for counts, 0.58 for presence/absence) are applied in `python/counting/01_counting.py`, not in the R scripts.
- `outputs/detection/<tag>/Fig4_per_species_test` is the version-1 style of Fig. 4; the manuscript figure is `outputs/figures/Fig4` (difficulty index from all detections).

---

## Citation

If you use this code or data in your work, please cite accordingly (citation details to be added upon publication).

---

## Contact

For questions about the analysis pipeline, please open an issue or contact the repository maintainer.
