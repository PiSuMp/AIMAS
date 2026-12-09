# =============================================================================
# 02_shannon_diversity_analysis.R
#
# PURPOSE:
#   Compare species diversity (Shannon index) between AI detections and manual
#   groundtruth transect data. Analyses are run on both the full species set
#   and a filtered set that excludes species with low detection reliability.
#
#   Outputs:
#     - Shannon index comparison (overall, by site, by observer)
#     - Paired statistical tests (t-test + Wilcoxon signed-rank)
#     - Plots saved to outputs/
#
# INPUTS:
#   data/condensedVideoCount_0.6.csv   — AI detection counts per video
#   data/transectData.xlsx       — Manual groundtruth transect data
#
# OUTPUTS (PDFs saved to outputs/):
#   shannon_overall.pdf
#   shannon_by_site.pdf
#   shannon_by_observer.pdf
#   shannon_filtered_overall.pdf
# =============================================================================

# ── Libraries ─────────────────────────────────────────────────────────────────
library(tidyr)
library(ggplot2)
library(reshape2)
library(tibble)
library(dplyr)
library(cowplot)
library(readxl)
library(stringr)
library(ggtext)
library(vegan)
library(rstudioapi)
library(tidyverse)

# ── Helper functions ───────────────────────────────────────────────────────────

# Convert count data to binary presence (1) / absence (0)
convert_to_presence_absence <- function(data) {
  pa <- data
  pa[, -1][pa[, -1] > 0] <- 1
  return(pa)
}

# Shannon diversity index for a single row of (presence/absence) counts
# H = -Σ p_i * ln(p_i)  where p_i = count_i / total_count
# Returns 0 when no species are detected.
shannon <- function(x) {
  x <- x[x > 0]
  if (length(x) == 0) return(0)
  p <- x / sum(x)
  -sum(p * log(p))
}

# Pivot shannon_comparison to long format, relabelling sources as "Groundtruth"
# and "Detections"
make_long <- function(df) {
  df %>%
    pivot_longer(
      cols      = c(shannon_groundtruth, shannon_detections),
      names_to  = "source",
      values_to = "shannon"
    ) %>%
    mutate(source = factor(source,
                           levels = c("shannon_groundtruth", "shannon_detections"),
                           labels = c("Groundtruth", "Detections")))
}

# It runs a Wilcoxon signed-rank test separately for each level of a grouping variable (e.g. each Site, or each observer ID), 
#and collects the results into a tidy table.

run_wilcoxon_group <- function(df, group_col, min_n = 6) {
  lapply(unique(df[[group_col]]), function(g) {   # loop over each group (e.g. "Banyuls", "GP1"...)
    sub <- df %>% dplyr::filter(.data[[group_col]] == g)  # subset to just that group
    
    p <- if (nrow(sub) < min_n) {         # if fewer than 6 paired observations...
      NA_real_                             # ...don't attempt the test (too little data)
    } else {
      withCallingHandlers(
        tryCatch(
          wilcox.test(sub$shannon_detections, sub$shannon_groundtruth, paired = TRUE)$p.value,
          error   = function(e) NA_real_   # return NA if test errors (e.g. all ties)
        ),
        warning = function(w) invokeRestart("muffleWarning")  # suppress "cannot compute exact p" warnings
      )
    }
    
    tibble(group = g, n = nrow(sub), p.value = p)  # one row per group
  }) %>%
    bind_rows() %>%
    mutate(significant = ifelse(is.na(p.value), "too few obs",
                                ifelse(p.value < 0.05, "Yes", "No"))) %>%
    arrange(desc(n))   # show groups with most observations first
}

# ── Species excluded from the filtered analysis ────────────────────────────────
# These species are removed due to low detection reliability or identification
# ambiguity in video transects.
EXCLUDED_SPECIES <- c(
  "Cryptocentrus steinhardti",
  "Serranus scriba",
  "Coris julis",
  "Caranx crysos",
  "Thalassoma pavo",
  "Cheilodipterus novemstriatus",
  "Scarus ghobban",
  "Pteragogus trispilus",
  "Vanderhorstia mertensi",
  "Lagocephalus suezensis",
  "Xyrichthys novacula"
)

# ── Initialisation ─────────────────────────────────────────────────────────────

current_dir <- if (nzchar(Sys.getenv("AIMAS_SCRIPT_DIR"))) Sys.getenv("AIMAS_SCRIPT_DIR") else dirname(rstudioapi::getSourceEditorContext()$path)
setwd(current_dir)
setwd("..")  # move to project root

# Load AI detection data
detections <- read.csv("data/condensedVideoCount.csv", sep = " ")
names(detections)[names(detections) == "Torquigener_flavimaculosus"] <- "Torquigener_hypselogeneion"

# Load manual groundtruth
groundtruth <- read_excel("data/transectData.xlsx")

# ── Align species columns ──────────────────────────────────────────────────────

species_detections        <- names(detections)[-1]
species_groundtruth       <- names(groundtruth)[-c(1:17)]
species_detections_spaces <- gsub("_", " ", species_detections)
common_species            <- intersect(species_groundtruth, species_detections_spaces)

species_mapping <- data.frame(
  detection        = species_detections,
  detection_spaces = species_detections_spaces,
  stringsAsFactors = FALSE
)

common_species_detections <- species_mapping %>%
  filter(detection_spaces %in% common_species) %>%
  pull(detection)

detections  <- detections  %>% dplyr::select(file, all_of(common_species_detections))
groundtruth <- groundtruth %>% dplyr::select(Videoname, Site, ID, all_of(common_species))
names(groundtruth)[names(groundtruth) == "Videoname"] <- "file"

metaData <- groundtruth[, 1:3]   # file, Site, ID

# ── Minimum detection filter ──────────────────────────────────────────────────
MIN_FISH_COUNT <- 1
detections[, -1][detections[, -1] <= MIN_FISH_COUNT] <- 0

# ── Match videos to groundtruth ───────────────────────────────────────────────
detections$file[!(detections$file %in% groundtruth$file)] <- NA
groundtruth[is.na(groundtruth)] <- 0
detections <- tidyr::drop_na(detections)
groundtruth <- groundtruth[, -c(2:3)]

# ── Convert to presence / absence ─────────────────────────────────────────────
groundtruth_pa <- convert_to_presence_absence(groundtruth)
detections_pa  <- convert_to_presence_absence(detections)

# ── Align column naming (underscores → spaces in detections) ──────────────────
detections_aligned <- detections_pa %>%
  rename_with(~ gsub("_", " ", .x), -file)

stopifnot(setequal(names(detections_aligned), names(groundtruth_pa)))

# ── Transect ordering metadata ────────────────────────────────────────────────
metaData_final <- metaData %>%
  mutate(GP_num = as.numeric(str_extract(ID, "\\d+"))) %>%
  arrange(Site, GP_num) %>%
  group_by(Site) %>%
  mutate(Site_n = row_number()) %>%
  ungroup() %>%
  mutate(
    Site_n_combined = paste0(Site, " ", Site_n),
    Site_n_combined = factor(Site_n_combined, levels = unique(Site_n_combined))
  ) %>%
  dplyr::select(file, Site_n_combined) %>%
  rename(variable = file)

# =============================================================================
# SPECIES SET (excluded unreliable species)
# =============================================================================

# Drop columns corresponding to excluded species from both matrices
exclude_cols <- function(df, species_vec) {
  # species_vec uses space-separated names; detections_aligned uses spaces too
  cols_to_drop <- species_vec[species_vec %in% names(df)]
  df %>% dplyr::select(-all_of(cols_to_drop))
}

# For groundtruth_pa the column names still use spaces (aligned above)
det_filtered <- exclude_cols(detections_aligned, EXCLUDED_SPECIES)
gt_filtered  <- exclude_cols(groundtruth_pa,     EXCLUDED_SPECIES)

shannon_gt_f  <- gt_filtered %>%
  rowwise() %>%
  mutate(shannon = shannon(c_across(-file))) %>%
  ungroup() %>%
  dplyr::select(file, shannon_groundtruth = shannon)

shannon_det_f <- det_filtered %>%
  rowwise() %>%
  mutate(shannon = shannon(c_across(-file))) %>%
  ungroup() %>%
  dplyr::select(file, shannon_detections = shannon)

shannon_comp_f <- shannon_gt_f %>%
  inner_join(shannon_det_f, by = "file") %>%
  inner_join(metaData %>% dplyr::select(file, Site, ID), by = "file") %>%
  mutate(difference = shannon_detections - shannon_groundtruth)

cat("\n── Summary (filtered species set) ─────────────────────────────────────────\n")
cat("Mean Shannon (Groundtruth): ", mean(shannon_comp_f$shannon_groundtruth), "\n")
cat("Mean Shannon (Detections):  ", mean(shannon_comp_f$shannon_detections),  "\n")
cat("Mean difference:            ", mean(shannon_comp_f$difference),          "\n\n")

ttest_f  <- t.test(shannon_comp_f$shannon_detections, shannon_comp_f$shannon_groundtruth, paired = TRUE)
wilcox_f <- wilcox.test(shannon_comp_f$shannon_detections, shannon_comp_f$shannon_groundtruth,
                        paired = TRUE, exact = FALSE)

cat("Paired t-test (filtered):\n"); print(ttest_f)
cat("\nWilcoxon signed-rank (filtered):\n"); print(wilcox_f)

# Normality check
long_f <- make_long(shannon_comp_f) %>%
  mutate(source = recode(source, "Groundtruth" = "Manual", "Detections" = "AI"),
         source = factor(source, levels = c("AI", "Manual")))

cat("\nShapiro-Wilk on AI Shannon:     p =", shapiro.test(filter(long_f, source == "AI")$shannon)$p.value, "\n")
cat("Shapiro-Wilk on Manual Shannon: p =", shapiro.test(filter(long_f, source == "Manual")$shannon)$p.value, "\n")

# ── PLOT 4: Filtered — overall ────────────────────────────────────────────────
p_t  <- ttest_f$p.value
p_w  <- wilcox_f$p.value

fmt_p <- function(p) {
  col <- if (p > 0.05) "#46934E" else "red"
  paste0("<span style='color:", col, "'>", if (p < 0.001) "< 0.001" else paste("=", round(p, 2)), "</span>")
}

ggplot(long_f, aes(x = source, y = shannon, fill = source)) +
  geom_boxplot(width = 0.4, outlier.shape = NA) +
  geom_jitter(width = 0.08, size = 2, color = "black", alpha = 0.7) +
  scale_fill_manual(values = c("Manual" = "darkgrey", "AI" = "white")) +
  labs(
    subtitle = paste0("Paired t-test p ", fmt_p(p_t), " | Wilcoxon p ", fmt_p(p_w)),
    x = NULL, y = "Shannon index (presence-absence)"
  ) +
  theme_minimal() +
  theme(
    legend.position  = "none",
    text             = element_text(size = 8),
    plot.subtitle    = element_markdown(),
    axis.text.x      = element_text(size = 15),
    axis.text.y      = element_text(size = 10),
    axis.title.y     = element_text(size = 15)
  )

dev.copy2pdf(file = "outputs/shannon_filtered_overall.pdf", height = 4, width = 4)
