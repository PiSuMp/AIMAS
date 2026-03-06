# AIMAS-MedSea: AI vs. Manual Fish Survey Analysis

> Evaluating the performance of an AI-based underwater fish detection system against manual expert transect surveys in the Mediterranean Sea.

---

## Overview

This repository contains the statistical analysis pipeline used to compare **AI-generated fish detections** from underwater video transects against **manual groundtruth counts** by expert observers. The work focuses on the Mediterranean Sea, with particular attention to **Non-Indigenous Species (NIS)** — primarily Lessepsian migrants — as indicators of biological invasion pressure.

Three complementary analyses are included:

| Script | Analysis |
|--------|----------|
| `01_presence_absence_analysis.R` | Species presence/absence tile plots, Frequency of Occurrence (FOO), and binary classification metrics |
| `02_shannon_diversity_analysis.R` | Shannon diversity index comparison (AI vs. manual), paired statistical tests, by-site and by-observer breakdowns |
| `03_NIS_percentage_analysis.R` | NIS percentage per transect — correlation, Bland-Altman agreement, site- and substrate-level comparisons |

---

## Repository Structure

```
AIMAS_MedSea/
│
├── data/
│   ├── Transects_Virginie.xlsx          # Manual groundtruth transect data
│   └── condensedVideoCount_0.6.csv      # AI detection counts (confidence ≥ 0.6)
│
├── R/
│   ├── 01_presence_absence_analysis.R   # Presence/absence, FOO, classification metrics
│   ├── 02_shannon_diversity_analysis.R  # Shannon diversity index comparison
│   └── 03_NIS_percentage_analysis.R     # NIS percentage correlation & site/substrate analysis
│
└── outputs/                             # Generated plots (PDFs, created at runtime)
```

---

## Data Description

### `data/Transects_Virginie.xlsx`
Manual fish counts recorded by expert observers along underwater video transects.

- **Rows**: individual transect videos
- **Columns 1–17**: metadata (video name, site, observer ID, substrate cover, etc.)
- **Columns 18+**: species abundance counts (one column per species, space-separated names)

### `data/condensedVideoCount_0.6.csv`
AI detection counts output from a YOLO-based fish detection model, post-processed with a confidence threshold of 0.6 and a heuristic aggregation step (`nheuristic`).

- **Column 1 (`file`)**: video filename matching `Transects_Virginie.xlsx`
- **Columns 2+**: raw detection counts per species per video (underscore-separated names)

> **Note:** Detections of ≤1 frame per video are zeroed out before analysis to remove single-frame noise (i.e. a species must appear in >1 frame to be counted).

---

## Species Notes

### Native vs. NIS classification
All 42 species in the dataset are classified as either **native Mediterranean** or **Non-Indigenous Species (NIS)**. The `native_status` vector at the top of each script encodes this classification.

### Excluded species
The following species are excluded from final analyses due to low detection reliability, visual similarity to other species, or identification ambiguity in video:

| Species | Reason |
|---------|--------|
| *Coris julis* | High visual variability (sexual dichromatism) |
| *Thalassoma pavo* | High visual variability (sexual dichromatism) |
| *Serranus scriba* | Often misidentified with *S. cabrilla* |
| *Caranx crysos* | Typically transient; rarely stationary in transect |
| *Scarus ghobban* | Rare; likely misidentification in AI |
| *Cryptocentrus steinhardti* | Cryptic; very low detection count |
| *Pteragogus trispilus* | Cryptic; very low detection count |
| *Cheilodipterus novemstriatus* | Very low detection count |

---

## Running the Analysis

### Prerequisites

Install the required R packages:

```r
install.packages(c(
  "tidyr", "ggplot2", "reshape2", "tibble", "dplyr", "cowplot",
  "readxl", "stringr", "ggtext", "vegan", "tidyverse",
  "lme4", "lmerTest", "e1071", "emmeans", "irr", "lubridate"
))
```

### Execution

Open each script in RStudio. Each script uses `rstudioapi::getSourceEditorContext()$path` to detect its own location and set the working directory to the project root automatically. Run scripts in order:

```
01_presence_absence_analysis.R  →  FOO plots, tile plots, classification metrics
02_shannon_diversity_analysis.R →  Shannon diversity comparison
03_NIS_percentage_analysis.R    →  NIS percentage, correlation, site/substrate plots
```

All PDF outputs are written to the `outputs/` directory.

> **Script 03 note:** This script requires a separate AI abundance CSV (`nheuristic_combined_all_classes.csv`). Update the `DATA_AI_PATH` variable at the top of the script to point to your file.

---

## Methods Summary

### Presence/Absence
- All count data is binarised (0/1) before analysis.
- **Tile plots** show species × transect detection overlap (red = manual only, yellow = AI; overlap = orange).
- **Frequency of Occurrence (FOO)** is the proportion of transects in which a species was detected.
- **Classification metrics** (Accuracy, Sensitivity, Specificity, TSS, Cohen's κ, F1) are calculated separately for native and NIS species sets.

### Shannon Diversity Index
- H = −Σ pᵢ ln(pᵢ) where pᵢ = relative abundance of species i
- Calculated per transect for both AI and manual datasets.
- Paired comparisons use **paired t-test** + **Wilcoxon signed-rank** test.
- Normality of differences assessed with Shapiro-Wilk.

### NIS Percentage
- NIS% = NIS_total / (native_total + NIS_total) × 100
- Uses raw abundance counts (not presence/absence).
- **Bland-Altman plot** used to assess limits of agreement between methods.
- **ICC (two-way, agreement)** measures absolute agreement.
- **Linear mixed-effects models** used to account for site and substrate variation.

---

## Output Plots

| File | Description |
|------|-------------|
| `presence_absence_native.pdf` | Species × transect tile plot — native species |
| `presence_absence_NIS.pdf` | Species × transect tile plot — NIS species |
| `presence_absence_combined.pdf` | Combined tile plot (NIS panel A, native panel B) |
| `FOO_NIS.pdf` | FOO bar chart — NIS species |
| `FOO_native.pdf` | FOO bar chart — native species |
| `FOO_combined.pdf` | Combined FOO chart with shared legend |
| `shannon_overall.pdf` | Overall Shannon index comparison (boxplot) |
| `shannon_by_site.pdf` | Shannon comparison faceted by site |
| `shannon_by_observer.pdf` | Shannon comparison faceted by observer |
| `shannon_filtered_overall.pdf` | Shannon comparison after species exclusions |
| `NIS_percentage_correlation.pdf` | AI vs. manual NIS% scatter plot |
| `NIS_bland_altman.pdf` | Bland-Altman agreement plot |
| `NIS_by_site.pdf` | Mean NIS% per site, AI vs. manual |
| `NIS_by_substrate.pdf` | Mean NIS% per substrate type, AI vs. manual |
| `NIS_site_substrate_combined.pdf` | Combined site + substrate plot |

---

## Citation

If you use this code or data in your work, please cite accordingly (citation details to be added upon publication).

---

## Contact

For questions about the analysis pipeline, please open an issue or contact the repository maintainer.
