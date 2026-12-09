# =============================================================================
# 01_presence_absence_analysis.R
#
# PURPOSE:
#   Compare AI-detected species presence/absence against manual groundtruth
#   transect data. Produces:
#     - Tile plots (heatmaps) of species x transect for native and non-native
#       (NIS = Non-Indigenous Species) fish
#     - Frequency of Occurrence (FOO) bar charts per species
#     - Binary classification metrics (accuracy, sensitivity, specificity,
#       TSS, Cohen's Kappa, F1) for both native and NIS species
#
# INPUTS:
#   data/condensedVideoCount.csv   — AI detection counts per video
#   data/Transects_Virginie.xlsx       — Manual groundtruth transect data
#
# OUTPUTS (PDFs saved to outputs/):
#   presence_absence_all.pdf
#   presence_absence_native.pdf
#   presence_absence_NIS.pdf
#   FOO_NIS.pdf
#   FOO_native.pdf
#   FOO_combined.pdf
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

# ── Helper functions ───────────────────────────────────────────────────────────

# Convert count data to binary presence (1) / absence (0)
convert_to_presence_absence <- function(data) {
  pa <- data
  pa[, -1][pa[, -1] > 0] <- 1
  return(pa)
}

# Replace duplicate rows in the 'file' column with NA (used for plotting)
replace_duplicates_with_na <- function(data) {
  data[duplicated(data$file), ] <- NA
  return(data)
}

# ── Native / NIS species lookup ────────────────────────────────────────────────
# TRUE  = native Mediterranean species
# FALSE = Non-Indigenous Species (NIS / Lessepsian migrants)
native_status <- c(
  Apogon_imberbis              = TRUE,
  Balistes_capriscus           = TRUE,
  Caranx_crysos                = TRUE,   # excluded from final analyses
  Chromis_chromis              = TRUE,
  Coris_julis                  = TRUE,   # excluded from final analyses
  Dentex_dentex                = TRUE,
  Diplodus_annularis           = TRUE,
  Diplodus_puntazzo            = TRUE,
  Diplodus_sargus              = TRUE,
  Diplodus_vulgaris            = TRUE,
  Epinephelus_aeneus           = TRUE,
  Epinephelus_costae           = TRUE,
  Epinephelus_marginatus       = TRUE,
  Liza_aurata                  = TRUE,
  Mullus_surmuletus            = TRUE,
  Muraena_helena               = TRUE,
  Mycteroperca_rubra           = TRUE,
  Oblada_melanura              = TRUE,
  Pagrus_pagrus                = TRUE,
  Sarpa_salpa                  = TRUE,
  Serranus_cabrilla            = TRUE,
  Serranus_scriba              = TRUE,   # excluded from final analyses
  Sparisoma_cretense           = TRUE,
  Symphodus_roissali           = TRUE,
  Symphodus_tinca              = TRUE,
  Thalassoma_pavo              = TRUE,   # excluded from final analyses
  Xyrichtys_novacula           = TRUE,
  Atherinomorus_forskalii      = FALSE,
  Cheilodipterus_novemstriatus = FALSE,  # excluded from final analyses
  Cryptocentrus_steinhardti    = FALSE,  # excluded from final analyses
  Fistularia_commersonii       = FALSE,
  Parupeneus_forsskali         = FALSE,
  Pempheris_rhomboidea         = FALSE,
  Pteragogus_trispilus         = FALSE,  # excluded from final analyses
  Pterois_miles                = FALSE,
  Sargocentron_rubrum          = FALSE,
  Scarus_ghobban               = FALSE,  # excluded from final analyses
  Siganus_luridus              = FALSE,
  Siganus_rivulatus            = FALSE,
  Stephanolepis_diaspros       = FALSE,
  Torquigener_hypselogeneion   = FALSE,
  Vanderhorstia_mertensi       = FALSE
)

# Species excluded from tile plots and FOO analyses due to
# low detection reliability or identification ambiguity
EXCLUDED_SPECIES <- c(
  "Scarus ghobban",
  "Coris julis",
  "Cryptocentrus steinhardti",
  "Thalassoma pavo",
  "Serranus scriba",
  "Xyrichthys nocavula",
  "Caranx crysos",
  "Pteragogus trispilus",
  "Cheilodipterus novemstriatus"
)

# ── Initialisation ─────────────────────────────────────────────────────────────

current_dir <- if (nzchar(Sys.getenv("AIMAS_SCRIPT_DIR"))) Sys.getenv("AIMAS_SCRIPT_DIR") else dirname(rstudioapi::getSourceEditorContext()$path)
setwd(current_dir)
setwd("..")  # move to project root

# Load AI detection data
detections <- read.csv("data/condensedVideoCount.csv", sep = " ")
# Rename misclassified column to correct taxonomy
names(detections)[names(detections) == "Torquigener_flavimaculosus"] <- "Torquigener_hypselogeneion"

# Load manual groundtruth
groundtruth <- read_excel("data/transectData.xlsx")

# ── Align species columns between AI and groundtruth ──────────────────────────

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
# Remove detections of ≤1 frame (likely noise, not a real fish observation)
MIN_FISH_COUNT <- 1
detections[, -1][detections[, -1] <= MIN_FISH_COUNT] <- 0

# ── Match detections to groundtruth videos ────────────────────────────────────
detections$file[!(detections$file %in% groundtruth$file)] <- NA
groundtruth[is.na(groundtruth)] <- 0
detections <- tidyr::drop_na(detections)
groundtruth <- groundtruth[, -c(2:3)]   # drop Site and ID (keep file + species)

# ── Convert to presence / absence ─────────────────────────────────────────────
groundtruth_pa <- convert_to_presence_absence(groundtruth)
detections_pa  <- convert_to_presence_absence(detections)

# ── Build metadata lookup for transect ordering ───────────────────────────────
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

# ── Reshape to long format for plotting ───────────────────────────────────────

reshape_for_plot <- function(pa_df, meta) {
  ordered_files <- as.character(meta$variable)
  pa_df <- pa_df[match(ordered_files, pa_df$file), ]
  trans <- as.data.frame(t(pa_df))
  names(trans) <- trans[1, ]
  trans <- trans[-1, ]
  sp <- row.names(trans)
  trans <- sapply(trans, as.numeric)
  trans <- as.data.frame(trans)
  trans <- cbind(species = sp, trans)
  rownames(trans) <- NULL
  melted <- melt(trans)
  melted$species <- gsub("_", " ", melted$species)
  left_join(meta, melted, by = "variable")
}

groundtruth_long <- reshape_for_plot(groundtruth_pa, metaData_final)
detections_long  <- reshape_for_plot(detections_pa,  metaData_final)

# Zero out NA in groundtruth for presence marks
groundtruth_long$value[groundtruth_long$value == 0] <- NA
groundtruth_long <- tidyr::drop_na(groundtruth_long)

# Filter to species with at least one detection/observation
gt_filtered <- groundtruth_long %>%
  group_by(species) %>%
  filter(sum(value, na.rm = TRUE) > 0) %>%
  ungroup() %>%
  filter(!species %in% EXCLUDED_SPECIES)

det_filtered <- detections_long %>%
  group_by(species) %>%
  filter(sum(value, na.rm = TRUE) > 0) %>%
  ungroup() %>%
  filter(!species %in% EXCLUDED_SPECIES)

# ── Split into native and NIS subsets ─────────────────────────────────────────

native_status_df <- tibble(species = names(native_status), status = unname(native_status))

add_status_and_abbrev <- function(df, all_transects) {
  # Capture the intended display order before complete() can drop it
  transect_levels <- levels(all_transects)
  if (is.null(transect_levels)) transect_levels <- unique(all_transects)
  
  df %>%
    mutate(species_clean = gsub(" ", "_", species)) %>%
    left_join(native_status_df %>% rename(species_clean = species), by = "species_clean") %>%
    complete(
      Site_n_combined = transect_levels,   # use the ordered character vector
      species         = species,
      fill            = list(value = 0)
    ) %>%
    # Re-apply factor with the correct order so ggplot respects it
    dplyr::mutate(
      Site_n_combined = factor(Site_n_combined, levels = transect_levels),
      species_abbrev  = sub("^(\\w)\\w*\\s", "\\1. ", species)
    )
}

all_transects <- unique(gt_filtered$Site_n_combined)

gt_native     <- add_status_and_abbrev(filter(gt_filtered,  !species %in% EXCLUDED_SPECIES), all_transects) %>% filter(status == TRUE)
gt_NIS        <- add_status_and_abbrev(filter(gt_filtered,  !species %in% EXCLUDED_SPECIES), all_transects) %>% filter(status == FALSE)
det_native    <- add_status_and_abbrev(filter(det_filtered, !species %in% EXCLUDED_SPECIES), all_transects) %>% filter(status == TRUE)
det_NIS       <- add_status_and_abbrev(filter(det_filtered, !species %in% EXCLUDED_SPECIES), all_transects) %>% filter(status == FALSE)

# ── Tile plot helper ───────────────────────────────────────────────────────────

tile_theme <- theme_bw() +
  theme(
    axis.text.x  = element_text(angle = 60, hjust = 1, size = 15),
    axis.text.y  = element_text(face = "italic", size = 20),
    axis.title.x = element_blank(),
    axis.title.y = element_blank()
  )

# ── Rename Transects ───────────────────────────────────────────────────────────
TRANSECT_ORDER <- unique(as.character(gt_filtered$variable))  # revision: one order for all layers
stopifnot(length(TRANSECT_ORDER) == 86, setequal(TRANSECT_ORDER, unique(as.character(det_filtered$variable))))
gt_filtered <- gt_filtered %>%
  mutate(id = as.factor(as.integer(factor(variable, levels = TRANSECT_ORDER))))

det_filtered <- det_filtered %>%
  mutate(id = as.factor(as.integer(factor(variable, levels = TRANSECT_ORDER))))

gt_native <- gt_native %>%
  mutate(id = as.factor(as.integer(factor(variable, levels = TRANSECT_ORDER))))

det_native <- det_native %>%
  mutate(id = as.factor(as.integer(factor(variable, levels = TRANSECT_ORDER))))

gt_NIS <- gt_NIS %>%
  mutate(id = as.factor(as.integer(factor(variable, levels = TRANSECT_ORDER))))

det_NIS <- det_NIS %>%
  mutate(id = as.factor(as.integer(factor(variable, levels = TRANSECT_ORDER))))


# ── PLOT 1: All species (native + NIS together) ────────────────────────────────
ggplot() +
  geom_tile(data = gt_filtered,  aes(as.factor(id), species, alpha = value),       fill = "red",    width = 0.95, height = 0.95) +
  geom_tile(data = det_filtered, aes(as.factor(id), species, alpha = value * 0.7), fill = "yellow", width = 0.95, height = 0.95) +
  coord_equal(expand = 0) +
  guides(alpha = "none") +
  scale_alpha_continuous(range = c(0, 1)) +
  tile_theme

dev.copy2pdf(file = "outputs/presence_absence_all.pdf", height = 8, width = 20)

# ── PLOT 2: Native species ─────────────────────────────────────────────────────
native_plot <- ggplot() +
  geom_tile(data = gt_native,  aes(as.factor(id), species_abbrev, alpha = value),       fill = "red",    width = 0.95, height = 0.95) +
  geom_tile(data = det_native, aes(as.factor(id), species_abbrev, alpha = value * 0.7), fill = "yellow", width = 0.95, height = 0.95) +
  scale_x_discrete(limits = levels(gt_native$id)) +
  coord_equal(expand = 0) +
  guides(alpha = "none") +
  scale_alpha_continuous(range = c(0, 1)) +
  tile_theme

native_plot
dev.copy2pdf(file = "outputs/presence_absence_native.pdf", height = 8, width = 20)

# ── PLOT 3: NIS species ────────────────────────────────────────────────────────
NIS_plot <- ggplot() +
  geom_tile(data = gt_NIS,  aes(as.factor(id), species_abbrev, alpha = value),       fill = "red",    width = 0.95, height = 0.95) +
  geom_tile(data = det_NIS, aes(as.factor(id), species_abbrev, alpha = value * 0.7), fill = "yellow", width = 0.95, height = 0.95) +
  coord_equal(expand = 0) +
  guides(alpha = "none") +
  scale_alpha_continuous(range = c(0, 1)) +
  tile_theme +
  theme(axis.text.y = element_text(color = "red", face = "italic", size = 20))
NIS_plot <- NIS_plot + scale_y_discrete(limits = sort(unique(c(as.character(gt_NIS$species_abbrev),
  as.character(det_NIS$species_abbrev), 'P. rhomboidea'))))  # revision: P. rhomboidea row (no records)

NIS_plot
dev.copy2pdf(file = "outputs/presence_absence_NIS.pdf", height = 8, width = 20)

# ── Combined tile plot (NIS top / native bottom) ───────────────────────────────
pgrid <- plot_grid(NIS_plot, native_plot, labels = c("A", "B"), ncol = 1, nrow = 2, label_size = 35)
plot_grid(pgrid, ncol = 2, rel_widths = c(1, 0.05))
dev.copy2pdf(file = "outputs/presence_absence_combined.pdf", height = 10, width = 30)

# =============================================================================
# BINARY CLASSIFICATION METRICS
# =============================================================================

compute_metrics <- function(gt_df, det_df, label = "Species") {
  gt_df  <- tidyr::drop_na(gt_df)

  joined <- full_join(
    gt_df  %>% dplyr::select(species, Site_n_combined, variable, gt_value  = value),
    det_df %>% dplyr::select(species, Site_n_combined, variable, det_value = value),
    by = c("species", "Site_n_combined", "variable")
  ) %>%
    mutate(
      gt_value  = ifelse(is.na(gt_value),  0, gt_value),
      det_value = ifelse(is.na(det_value), 0, det_value)
    )

  TP <- sum(joined$gt_value == 1 & joined$det_value == 1)
  FP <- sum(joined$gt_value == 0 & joined$det_value == 1)
  TN <- sum(joined$gt_value == 0 & joined$det_value == 0)
  FN <- sum(joined$gt_value == 1 & joined$det_value == 0)

  total       <- TP + FP + TN + FN
  accuracy    <- (TP + TN) / total
  sensitivity <- TP / (TP + FN)
  specificity <- TN / (TN + FP)
  tss         <- sensitivity + specificity - 1
  po          <- (TP + TN) / total
  pe          <- ((TP + FN) * (TP + FP) + (FP + TN) * (FN + TN)) / (total^2)
  kappa       <- (po - pe) / (1 - pe)
  precision   <- TP / (TP + FP)
  f1          <- 2 * (precision * sensitivity) / (precision + sensitivity)

  cat("\n══════════════════════════════════════\n")
  cat(" Classification Metrics —", label, "\n")
  cat("══════════════════════════════════════\n")
  cat(sprintf(" TP: %d  FP: %d  TN: %d  FN: %d\n", TP, FP, TN, FN))
  cat(sprintf(" Accuracy:     %.4f\n", accuracy))
  cat(sprintf(" Sensitivity:  %.4f  (Recall / TPR)\n", sensitivity))
  cat(sprintf(" Specificity:  %.4f  (TNR)\n", specificity))
  cat(sprintf(" TSS:          %.4f\n", tss))
  cat(sprintf(" Cohen's κ:    %.4f\n", kappa))
  cat(sprintf(" Precision:    %.4f  (PPV)\n", precision))
  cat(sprintf(" F1 Score:     %.4f\n", f1))
}

compute_metrics(gt_NIS,    det_NIS,    "NIS")
compute_metrics(gt_native, det_native, "Native")

# =============================================================================
# FREQUENCY OF OCCURRENCE (FOO) ANALYSIS
# =============================================================================

# Recalculate on full (non-melted) presence/absence matrices
colnames(groundtruth_pa) <- str_replace_all(colnames(groundtruth_pa), " ", "_")

detections_foo  <- detections_pa %>%
  pivot_longer(-file, names_to = "species", values_to = "detected") %>%
  group_by(species) %>%
  summarise(freq_detection = mean(detected, na.rm = TRUE))

groundtruth_foo <- groundtruth_pa %>%
  pivot_longer(-file, names_to = "species", values_to = "detected") %>%
  group_by(species) %>%
  summarise(freq_groundtruth = mean(detected, na.rm = TRUE))

foo_comparison <- detections_foo %>%
  full_join(groundtruth_foo, by = "species") %>%
  replace_na(list(freq_detection = 0, freq_groundtruth = 0)) %>%
  left_join(native_status_df, by = "species") %>%
  arrange(species)

# Helper: long format with AI/Manual labels, ordered by ascending difference
prepare_foo_long <- function(df) {
  ordered_spp <- df %>%
    mutate(diff = abs(freq_detection - freq_groundtruth)) %>%
    arrange(diff) %>%
    pull(species)

  df %>%
    pivot_longer(cols = c(freq_detection, freq_groundtruth),
                 names_to = "method", values_to = "frequency") %>%
    mutate(
      method  = recode(method, freq_detection = "AI", freq_groundtruth = "Manual"),
      species = factor(species, levels = ordered_spp),
      species_abbrev = sub("^(\\w)\\w*_(.*)", "\\1. \\2", gsub(" ", "_", species)),
      species_abbrev = gsub("_", " ", species_abbrev),
      species_abbrev = factor(species_abbrev, levels = gsub(
        "_", " ",
        sub("^(\\w)\\w*_(.*)", "\\1. \\2", gsub(" ", "_", levels(species)))
      ))
    )
}

# Species to exclude from FOO plots (same list used for tile plots)
EXCLUDED_FOO <- c(
  "Cryptocentrus_steinhardti", "Cheilodipterus_novemstriatus",
  "Pteragogus_trispilus",
  "Scarus_ghobban",
  "Coris_julis", "Thalassoma_pavo", "Serranus_scriba",
  "Xyrichthys_nocavula", "Caranx_crysos"
)

foo_NIS    <- foo_comparison %>% filter(status == FALSE, !species %in% EXCLUDED_FOO)
foo_native <- foo_comparison %>% filter(status == TRUE,  !species %in% EXCLUDED_FOO)

foo_long_NIS    <- prepare_foo_long(foo_NIS)
foo_long_native <- prepare_foo_long(foo_native)

foo_bar_theme <- function(axis_col = "black") {
  list(
    theme_minimal(),
    theme(
      text         = element_text(size = 15),
      axis.text.x  = element_markdown(angle = 45, hjust = 1, face = "italic", color = axis_col),
      axis.title.x = element_blank(),
      legend.position = "none"
    ),
    scale_fill_manual(values = c("Manual" = "darkgrey", "AI" = "white")),
    labs(y = "Frequency of Occurrence [%]", fill = "Method"),
    ylim(0, 100.5)
  )
}

# ── PLOT: FOO NIS ──────────────────────────────────────────────────────────────
NIS_foo_plot <- ggplot(foo_long_NIS,
                       aes(x = species_abbrev, y = 100 * frequency, fill = method)) +
  geom_hline(yintercept = c(25, 50, 75, 100), color = "grey80") +
  geom_bar(stat = "identity", position = "dodge", color = "black") +
  foo_bar_theme("black")

NIS_foo_plot
dev.copy2pdf(file = "outputs/FOO_NIS.pdf", height = 8, width = 12)

# ── PLOT: FOO Native ──────────────────────────────────────────────────────────
native_foo_plot <- ggplot(foo_long_native,
                          aes(x = species_abbrev, y = 100 * frequency, fill = method)) +
  geom_hline(yintercept = c(25, 50, 75, 100), color = "grey80") +
  geom_bar(stat = "identity", position = "dodge", color = "black") +
  foo_bar_theme("black")

native_foo_plot
dev.copy2pdf(file = "outputs/FOO_native.pdf", height = 8, width = 12)

# ── Combined FOO plot with shared legend ──────────────────────────────────────
# Build a version of NIS plot that retains the legend (for extraction)
legend_plot <- NIS_foo_plot +
  theme(legend.position = "right")

grobs  <- ggplotGrob(legend_plot)$grobs
legend <- grobs[[which(sapply(grobs, function(x) x$name) == "guide-box")]]

pgrid <- plot_grid(NIS_foo_plot, native_foo_plot, labels = c("A", "B"), ncol = 1, nrow = 2)
plot_grid(pgrid, legend, ncol = 2, rel_widths = c(1, 0.2))
dev.copy2pdf(file = "outputs/FOO_combined.pdf", height = 9, width = 7.5)

# ── FOO statistics ─────────────────────────────────────────────────────────────
# Test whether AI and manual FOO differ significantly across all analysed species
foo_all <- bind_rows(foo_NIS, foo_native)
foo_wide <- foo_all %>%
  dplyr::select(species, freq_detection, freq_groundtruth) %>%
  mutate(diff = freq_detection - freq_groundtruth)

sh <- shapiro.test(foo_wide$diff)
cat("\nShapiro-Wilk on FOO differences: p =", round(sh$p.value, 4), "\n")

if (sh$p.value > 0.05) {
  cat("Using paired t-test (differences appear normal)\n")
  print(t.test(foo_wide$freq_detection, foo_wide$freq_groundtruth, paired = TRUE))
} else {
  cat("Using Wilcoxon signed-rank test (non-normal differences)\n")
  print(wilcox.test(foo_wide$freq_detection, foo_wide$freq_groundtruth, paired = TRUE))
}

# Per-species absolute FOO difference
diff_per_species <- foo_wide %>%
  mutate(abs_diff = abs(diff) * 100) %>%
  arrange(desc(abs_diff))

cat("\nPer-species absolute FOO difference (%):\n")
print(diff_per_species[, c("species", "abs_diff")])
cat(sprintf("\nMean absolute FOO difference: %.1f%%\n", mean(diff_per_species$abs_diff)))
