# =============================================================================
# 03_NIS_percentage_analysis.R
#
# PURPOSE:
#   Compare the percentage of Non-Indigenous Species (NIS) in fish assemblages
#   as estimated by AI detections vs. manual groundtruth counts.
#
#   Analyses include:
#     - Correlation between AI and manual NIS percentage per transect
#     - Bland-Altman agreement plot
#     - Site-level and substrate-level comparisons with error bars
#     - Statistical tests (Pearson correlation, paired t-test, Wilcoxon,
#       ICC, linear mixed-effects models)
#
# INPUTS:
#   data/transectData.xlsx           — Manual groundtruth transect data
#   (AI counts loaded from a separate path; update DATA_AI_PATH below)
#
# NOTE:
#   This script uses raw abundance counts (not presence/absence) to compute
#   NIS percentage = NIS_total / (native_total + NIS_total) × 100.
#   Update DATA_AI_PATH to the location of your abundance CSV.
#
# OUTPUTS (PDFs saved to outputs/):
#   NIS_percentage_correlation.pdf
#   NIS_bland_altman.pdf
#   NIS_by_site.pdf
#   NIS_by_substrate.pdf
#   NIS_site_substrate_combined.pdf
# =============================================================================

# ── Libraries ─────────────────────────────────────────────────────────────────
library(readxl)
library(dplyr)
library(tidyr)
library(ggplot2)
library(readr)
library(lubridate)
library(tibble)
library(e1071)
library(emmeans)
library(lme4)
library(lmerTest)
library(cowplot)
library(irr)
library(rstudioapi)

# ── Path configuration ────────────────────────────────────────────────────────

current_dir <- dirname(rstudioapi::getSourceEditorContext()$path)
setwd(current_dir)
setwd("..")  # move to project root

# Path to the AI abundance CSV (update if filename differs)
DATA_AI_PATH <- "data/nheuristic_combined_all_classes.csv"

# ── Native / NIS species lookup ────────────────────────────────────────────────
native_status <- c(
  Apogon_imberbis              = TRUE,
  Balistes_capriscus           = TRUE,
  Caranx_crysos                = TRUE,
  Chromis_chromis              = TRUE,
  Coris_julis                  = TRUE,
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
  Serranus_scriba              = TRUE,
  Sparisoma_cretense           = TRUE,
  Symphodus_roissali           = TRUE,
  Symphodus_tinca              = TRUE,
  Thalassoma_pavo              = TRUE,
  Xyrichtys_novacula           = TRUE,
  Atherinomorus_forskalii      = FALSE,
  Cheilodipterus_novemstriatus = FALSE,
  Cryptocentrus_steinhardti    = FALSE,
  Fistularia_commersonii       = FALSE,
  Parupeneus_forsskali         = FALSE,
  Pempheris_rhomboidea         = FALSE,
  Pteragogus_trispilus         = FALSE,
  Pterois_miles                = FALSE,
  Sargocentron_rubrum          = FALSE,
  Scarus_ghobban               = FALSE,
  Siganus_luridus              = FALSE,
  Siganus_rivulatus            = FALSE,
  Stephanolepis_diaspros       = FALSE,
  Torquigener_hypselogeneion   = FALSE,
  Vanderhorstia_mertensi       = FALSE
)

native_df <- data.frame(
  species = names(native_status),
  native  = as.logical(native_status)
)

# Species excluded from analyses due to unreliable detection
EXCLUDED_SPECIES <- c(
  "Coris_julis",
  "Thalassoma_pavo",
  "Serranus_scriba",
  "Caranx_crysos",
  "Scarus_ghobban",
  "Cryptocentrus_steinhardti",
  "Pteragogus_trispilus",
  "Cheilodipterus_novemstriatus"
)

# ── Load and prepare manual data ──────────────────────────────────────────────

manual_data <- read_excel("data/transectData.xlsx")
manual_data <- manual_data[, -2:-17]                          # drop metadata cols 2–17
manual_data <- manual_data[, -ncol(manual_data)]              # drop last col (empty/notes)
names(manual_data) <- gsub(" ", "_", names(manual_data))
names(manual_data)[names(manual_data) == "Videoname"] <- "videoname"
manual_data$Method <- "Manual"

# ── Load and prepare AI data ──────────────────────────────────────────────────

automated_data <- read.csv(DATA_AI_PATH)

# Fix known column-name typos in AI output
names(automated_data)[names(automated_data) == "Signaus_luridus"]       <- "Siganus_luridus"
names(automated_data)[names(automated_data) == "Epinephelus_costea"]    <- "Epinephelus_costae"
names(automated_data)[names(automated_data) == "Torquigener_flavimaculosus"] <- "Torquigener_hypselogeneion"

automated_data$Method <- "AI"

# Exclude the night transect (unreliable detections in low-light conditions)
automated_data <- subset(automated_data, videoname != "transect_20241106_PM2_GP4")

# ── Merge to common species columns ───────────────────────────────────────────

common_cols       <- intersect(names(manual_data), names(automated_data))
manual_data       <- manual_data       %>% dplyr::select(all_of(common_cols))
automated_data    <- automated_data    %>% dplyr::select(all_of(common_cols))
combined_data     <- bind_rows(manual_data, automated_data)
combined_data[is.na(combined_data)] <- 0

# ── Remove excluded species ───────────────────────────────────────────────────

combined_data <- combined_data %>%
  dplyr::select(-any_of(EXCLUDED_SPECIES))

# ── Compute NIS percentage per transect ───────────────────────────────────────

species_cols         <- names(native_status)
valid_species        <- intersect(species_cols, names(combined_data))
valid_native_status  <- native_status[species_cols %in% valid_species]

combined_data$native_total     <- rowSums(combined_data[, valid_species[valid_native_status],  drop = FALSE], na.rm = TRUE)
combined_data$non_native_total <- rowSums(combined_data[, valid_species[!valid_native_status], drop = FALSE], na.rm = TRUE)
combined_data$percentage       <- (combined_data$non_native_total /
                                    (combined_data$native_total + combined_data$non_native_total)) * 100

cat("── Mean NIS percentage ──────────────────────────────────────────────────────\n")
cat("AI:     ", round(mean(subset(combined_data, Method == "AI")$percentage,     na.rm = TRUE), 1), "%\n")
cat("Manual: ", round(mean(subset(combined_data, Method == "Manual")$percentage, na.rm = TRUE), 1), "%\n\n")

# ── Correlation dataset (only transects present in both AI and manual) ─────────

correlation_data <- combined_data %>%
  dplyr::filter(videoname %in% videoname[duplicated(videoname)])

correlation_wide <- correlation_data %>%
  dplyr::select(videoname, Method, percentage) %>%
  pivot_wider(names_from = Method, values_from = percentage) %>%
  tidyr::drop_na()

# ── Statistics ────────────────────────────────────────────────────────────────

cat("── Pearson correlation ──────────────────────────────────────────────────────\n")
cor_result <- cor.test(correlation_wide$Manual, correlation_wide$AI)
print(cor_result)

cat("\n── Paired t-test ────────────────────────────────────────────────────────────\n")
print(t.test(correlation_wide$Manual, correlation_wide$AI, paired = FALSE))

cat("\n── Wilcoxon signed-rank ─────────────────────────────────────────────────────\n")
print(wilcox.test(correlation_wide$Manual, correlation_wide$AI, paired = FALSE))

cat("\n── Intraclass Correlation Coefficient (ICC, two-way agreement) ──────────────\n")
print(icc(data.frame(Manual = correlation_wide$Manual, AI = correlation_wide$AI),
          model = "twoway", type = "agreement"))

cat("\n── Bland-Altman: mean difference ────────────────────────────────────────────\n")
correlation_wide$mean <- (correlation_wide$Manual + correlation_wide$AI) / 2
correlation_wide$diff <- correlation_wide$Manual - correlation_wide$AI
cat("Mean bias (Manual − AI):", round(mean(correlation_wide$diff), 2), "%\n")

# ── PLOT 1: Correlation scatter ───────────────────────────────────────────────
ggplot(correlation_wide, aes(x = Manual, y = AI)) +
  geom_abline(intercept = 0, color = "red", linetype = 2, linewidth = 3) +
  geom_point(size = 3.5) +
  labs(x = "Percentage NIS (Manual)", y = "Percentage NIS (AI)") +
  xlim(-0.1, 100.1) +
  ylim(-0.1, 100.1) +
  theme_bw() +
  theme(text = element_text(size = 20),
        axis.text.x = element_text(angle = 25),
        axis.text.y = element_text(angle = 25))

dev.copy2pdf(file = "outputs/NIS_percentage_correlation.pdf", height = 4, width = 8)

# ── PLOT 2: Bland-Altman agreement ────────────────────────────────────────────
mean_diff  <- mean(correlation_wide$diff)
sd_diff    <- sd(correlation_wide$diff)
upper_loa  <- mean_diff + 1.96 * sd_diff
lower_loa  <- mean_diff - 1.96 * sd_diff

ggplot(correlation_wide, aes(x = mean, y = diff)) +
  annotate("rect", xmin = -Inf, xmax = Inf, ymin = lower_loa, ymax = upper_loa,
           alpha = 0.15, fill = "green") +
  geom_point(color = "blue", size = 4, alpha = 0.7) +
  geom_hline(yintercept = mean_diff,  color = "red",       linewidth = 1.5) +
  geom_hline(yintercept = upper_loa,  color = "darkgreen", linetype = "dashed", linewidth = 1.5) +
  geom_hline(yintercept = lower_loa,  color = "darkgreen", linetype = "dashed", linewidth = 1.5) +
  annotate("text", x = max(correlation_wide$mean), y = mean_diff,
           label = "Mean",        color = "red",       hjust = 1.1, vjust = -0.8, size = 6) +
  annotate("text", x = max(correlation_wide$mean), y = upper_loa,
           label = "Upper LoA",   color = "darkgreen", hjust = 1.1, vjust = -0.8, size = 6) +
  annotate("text", x = max(correlation_wide$mean), y = lower_loa,
           label = "Lower LoA",   color = "darkgreen", hjust = 1.1, vjust =  1.3, size = 6) +
  labs(
    x = expression(bar(X) ~ "(Mean of Manual and AI)"),
    y = expression(Delta ~ "(" * Manual - AI * ")")
  ) +
  theme_minimal(base_size = 18)

dev.copy2pdf(file = "outputs/NIS_bland_altman.pdf", height = 4, width = 8)

# =============================================================================
# SITE-LEVEL ANALYSIS
# =============================================================================

metaData <- read_excel("data/transectData.xlsx") %>%
  .[, -18:-ncol(.)] %>%
  rename(videoname = Videoname)

meta_combined <- left_join(metaData, combined_data, by = "videoname")

# Summary per site × method
per_site <- meta_combined %>%
  group_by(Site, Method) %>%
  summarise(mean_pct = mean(percentage, na.rm = TRUE),
            sd_pct   = sd(percentage,   na.rm = TRUE), .groups = "drop")

# Fixed display order: reefs of interest first, then descending manual NIS
FIXED_SITES   <- c("Pin", "Lim", "Nep")
other_sites   <- per_site %>%
  filter(Method == "Manual", !Site %in% FIXED_SITES) %>%
  arrange(desc(mean_pct)) %>% pull(Site)
site_order    <- c(FIXED_SITES, other_sites)

per_site      <- per_site %>% mutate(Site = factor(Site, levels = site_order))

# ── Legend plot (for extraction) ─────────────────────────────────────────────
legend_bar_plot <- ggplot(per_site, aes(x = Site, y = mean_pct, fill = Method, group = Method)) +
  geom_bar(stat = "identity", color = "black", width = 0.75, position = position_dodge(0.75)) +
  geom_errorbar(aes(ymin = pmax(0, mean_pct - sd_pct), ymax = pmin(100, mean_pct + sd_pct)),
                position = position_dodge(0.9), width = 0.25) +
  labs(x = "Substrate", y = "Average Percentage NIS") +
  theme_bw() +
  theme(text = element_text(size = 28), axis.text.x = element_text(angle = 25, hjust = 1)) +
  scale_fill_manual(values = c("AI" = "white", "Manual" = "darkgrey"))

site_plot <- legend_bar_plot +
  labs(x = "Site", y = "NIS [%]") +
  theme(text = element_text(size = 20), legend.position = "none")

site_plot
dev.copy2pdf(file = "outputs/NIS_by_site.pdf", height = 4, width = 8)

# Statistical test: do AI and manual differ by site?
stats_site <- meta_combined %>%
  dplyr::select(Site, Method, percentage) %>%
  group_by(Site, Method) %>%
  mutate(rep = row_number()) %>%
  ungroup() %>%
  pivot_wider(names_from = Method, values_from = percentage) %>%
  mutate(diff = Manual - AI)

cat("\n── Site-level paired t-test ─────────────────────────────────────────────────\n")
print(t.test(stats_site$Manual, stats_site$AI, paired = TRUE))
cat("\n── Site-level Wilcoxon ──────────────────────────────────────────────────────\n")
print(wilcox.test(stats_site$Manual, stats_site$AI, paired = TRUE))

# Linear mixed-effects model with Site as random effect
m_site <- lmer(percentage ~ Method + (1 | Site), data = meta_combined %>%
                 dplyr::select(Site, Method, percentage))
cat("\n── LME model (random intercept per Site) ───────────────────────────────────\n")
print(summary(m_site))

# =============================================================================
# SUBSTRATE-LEVEL ANALYSIS
# =============================================================================

substrate_cols <- c("Roc", "Blocks_L", "Blocks_S", "Sand", "Posidonias", "Algae", "Cynod", "Halop")

substrate_data <- meta_combined %>%
  rowwise() %>%
  dplyr::mutate(
    # Create named vector of non-NA substrate values
    sorted_substrates = list(sort(setNames(
      unlist(c_across(all_of(substrate_cols))),
      substrate_cols
    )[!is.na(c_across(all_of(substrate_cols)))], decreasing = TRUE))
  ) %>%
  dplyr::mutate(
    MainSubstrate = {
      ss <- sorted_substrates
      if (length(ss) == 0) {
        NA_character_
      } else {
        top1 <- names(ss)[1]
        val1 <- ss[1]
        if (val1 >= 0.75) {
          top1
        } else if (length(ss) > 1) {
          top1
        } else {
          top1
        }
      }
    }
  ) %>%
  ungroup() %>%
  dplyr::mutate(MainSubstrate = factor(MainSubstrate))

# Recode to human-readable labels
levels(substrate_data$MainSubstrate)[levels(substrate_data$MainSubstrate) == "Posidonias"] <- "Posidonia"
levels(substrate_data$MainSubstrate)[levels(substrate_data$MainSubstrate) == "Roc"]       <- "Rocks"
levels(substrate_data$MainSubstrate)[levels(substrate_data$MainSubstrate) == "Sand"]      <- "Sand"

per_substrate <- substrate_data %>%
  group_by(MainSubstrate, Method) %>%
  summarise(mean_pct = mean(percentage, na.rm = TRUE),
            sd_pct   = sd(percentage,   na.rm = TRUE), .groups = "drop")

substrate_order <- per_substrate %>%
  filter(Method == "Manual") %>%
  arrange(desc(mean_pct)) %>%
  pull(MainSubstrate)

per_substrate <- per_substrate %>%
  mutate(MainSubstrate = factor(MainSubstrate, levels = substrate_order))

substrate_plot <- ggplot(per_substrate,
                         aes(x = MainSubstrate, y = mean_pct, fill = Method, group = Method)) +
  geom_bar(stat = "identity", position = position_dodge(0.9), color = "black") +
  geom_errorbar(aes(ymin = pmax(0, mean_pct - sd_pct), ymax = pmin(100, mean_pct + sd_pct)),
                position = position_dodge(0.9), width = 0.25) +
  labs(x = "Substrate", y = "NIS [%]") +
  theme_bw() +
  theme(text = element_text(size = 20),
        axis.text.x = element_text(angle = 25, hjust = 1),
        legend.position = "none") +
  scale_fill_manual(values = c("AI" = "white", "Manual" = "darkgrey"))

substrate_plot
dev.copy2pdf(file = "outputs/NIS_by_substrate.pdf", height = 6, width = 6)

stats_substrate <- substrate_data %>%
  dplyr::select(MainSubstrate, Method, percentage) %>%
  group_by(MainSubstrate, Method) %>%
  mutate(rep = row_number()) %>%
  ungroup() %>%
  pivot_wider(names_from = Method, values_from = percentage) %>%
  mutate(diff = Manual - AI)

cat("\n── Substrate-level paired t-test ───────────────────────────────────────────\n")
print(t.test(stats_substrate$Manual, stats_substrate$AI, paired = TRUE))
cat("\n── Substrate-level Wilcoxon ────────────────────────────────────────────────\n")
print(wilcox.test(stats_substrate$Manual, stats_substrate$AI, paired = TRUE))

# ── COMBINED PLOT: Site (A) + Substrate (B) + shared legend ───────────────────
grobs  <- ggplotGrob(legend_bar_plot)$grobs
legend <- grobs[[which(sapply(grobs, function(x) x$name) == "guide-box")]]

bottom_row <- plot_grid(NULL, substrate_plot, legend, ncol = 3, rel_widths = c(0, 0.7, 0.3))
pgrid      <- plot_grid(site_plot, bottom_row, labels = c("A", "B"),
                        ncol = 1, label_size = 25, rel_heights = c(1, 1))
plot_grid(pgrid, ncol = 2, rel_widths = c(1, 0))

dev.copy2pdf(file = "outputs/NIS_site_substrate_combined.pdf", height = 8, width = 9)
