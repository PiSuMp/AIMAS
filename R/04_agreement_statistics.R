# =============================================================================
# 04_agreement_statistics.R  — Ecological Informatics, Revision I
#
# Agreement statistics requested by the Editor / R1 / R2:
#   paired AI–manual differences with 95% CIs, Bland–Altman limits of agreement
#   (with CIs), Lin's concordance correlation coefficient (CCC), ICC(A,1),
#   correctly paired tests, and residual diagnostics for the NIS mixed model.
#
# Data preparation follows R/02_ and R/03_ exactly.
#
# Run from the project root:  Rscript R/04_agreement_statistics.R
# OUTPUTS: outputs/agreement/
# =============================================================================

suppressPackageStartupMessages({
  library(readxl); library(dplyr); library(tidyr); library(irr)
  library(lme4); library(lmerTest); library(ggplot2)
})
set.seed(42)

ROOT <- "."                     # project root (contains data/)
OUT  <- "outputs/agreement"
# optional: Rscript R/04_agreement_statistics.R <project root> <output dir>
.a <- commandArgs(trailingOnly = TRUE)
if (length(.a) >= 2) { ROOT <- .a[1]; OUT <- .a[2] }
dir.create(OUT, showWarnings = FALSE, recursive = TRUE)
sink(file.path(OUT, "revision_agreement_log.txt"), split = TRUE)

# ── Agreement helpers ─────────────────────────────────────────────────────────
ccc <- function(x, y, conf = 0.95) {            # Lin (1989), Fisher-z CI
  n  <- length(x); mx <- mean(x); my <- mean(y)
  sx <- var(x) * (n - 1) / n; sy <- var(y) * (n - 1) / n
  sxy <- cov(x, y) * (n - 1) / n
  rc <- 2 * sxy / (sx + sy + (mx - my)^2)
  r  <- cor(x, y)
  u  <- (mx - my) / (sx * sy)^0.25
  se <- sqrt(((1 - r^2) * rc^2 * (1 - rc^2) / r^2 +
              2 * rc^3 * (1 - rc) * u^2 / r -
              rc^4 * u^4 / (2 * r^2)) / (n - 2))
  z  <- atanh(rc); q <- qnorm(1 - (1 - conf) / 2)
  c(ccc = rc, lwr = tanh(z - q * se), upr = tanh(z + q * se),
    precision_r = r, accuracy_Cb = rc / r)
}

bland_altman <- function(ai, man) {             # d = AI − Manual
  d <- ai - man; n <- length(d); m <- mean(d); s <- sd(d)
  tq <- qt(0.975, n - 1)
  se_m <- s / sqrt(n); se_l <- s * sqrt(3 / n)   # Bland & Altman 1999
  boot_m <- replicate(5000, mean(sample(d, replace = TRUE)))
  data.frame(
    n = n,
    mean_diff = m, mean_lwr = m - tq * se_m, mean_upr = m + tq * se_m,
    boot_lwr = unname(quantile(boot_m, .025)), boot_upr = unname(quantile(boot_m, .975)),
    median_diff = median(d), mean_abs_diff = mean(abs(d)),
    LoA_lwr = m - 1.96 * s, LoA_lwr_lo = m - 1.96 * s - tq * se_l, LoA_lwr_hi = m - 1.96 * s + tq * se_l,
    LoA_upr = m + 1.96 * s, LoA_upr_lo = m + 1.96 * s - tq * se_l, LoA_upr_hi = m + 1.96 * s + tq * se_l,
    prop_bias_slope = unname(coef(lm(d ~ I((ai + man) / 2)))[2]),
    prop_bias_p     = summary(lm(d ~ I((ai + man) / 2)))$coefficients[2, 4]
  )
}

report <- function(ai, man, label, unit) {
  cat("\n=====================================================================\n")
  cat(" ", label, "  (difference = AI − Manual, unit:", unit, ")\n")
  cat("=====================================================================\n")
  ba <- bland_altman(ai, man)
  print(t(round(ba, 3)))
  cc <- ccc(ai, man)
  cat("\nLin's CCC:", round(cc["ccc"], 3), " [", round(cc["lwr"], 3), ",", round(cc["upr"], 3), "]",
      "  precision (Pearson r) =", round(cc["precision_r"], 3),
      "  accuracy (C_b) =", round(cc["accuracy_Cb"], 3), "\n")
  ic <- icc(cbind(man, ai), model = "twoway", type = "agreement", unit = "single")
  cat("ICC(A,1):", round(ic$value, 3), " [", round(ic$lbound, 3), ",", round(ic$ubound, 3), "]\n")
  cat("Paired t-test p =", signif(t.test(ai, man, paired = TRUE)$p.value, 3),
      " | Wilcoxon signed-rank p =", signif(wilcox.test(ai, man, paired = TRUE, exact = FALSE)$p.value, 3),
      " | Shapiro (diffs) p =", signif(shapiro.test(ai - man)$p.value, 3), "\n")
  invisible(cbind(label = label, ba, ccc = cc["ccc"], ccc_lwr = cc["lwr"], ccc_upr = cc["upr"],
                  pearson_r = cc["precision_r"], icc = ic$value, icc_lwr = ic$lbound, icc_upr = ic$ubound))
}

ba_plot <- function(ai, man, xlab, file) {
  df <- data.frame(m = (ai + man) / 2, d = ai - man)
  mu <- mean(df$d); s <- sd(df$d)
  p <- ggplot(df, aes(m, d)) +
    annotate("rect", xmin = -Inf, xmax = Inf, ymin = mu - 1.96 * s, ymax = mu + 1.96 * s,
             alpha = .12, fill = "grey40") +
    geom_hline(yintercept = 0, colour = "grey50") +
    geom_hline(yintercept = mu, linewidth = 1) +
    geom_hline(yintercept = mu + c(-1.96, 1.96) * s, linetype = 2) +
    geom_point(size = 2, alpha = .7) +
    labs(x = paste("Mean of AI and manual", xlab), y = paste("AI − manual", xlab)) +
    theme_bw(base_size = 13)
  ggsave(file.path(OUT, file), p, width = 6, height = 4)
}

results <- list()

# =============================================================================
# 1. NIS PERCENTAGE PER TRANSECT  (as in 03_NIS_percentage_analysis.R)
#    NHeuristic counts (conf 0.35, nFrames 13); 8 species excluded; night transect excluded
# =============================================================================
native_status <- c(
  Apogon_imberbis=T, Balistes_capriscus=T, Caranx_crysos=T, Chromis_chromis=T, Coris_julis=T,
  Dentex_dentex=T, Diplodus_annularis=T, Diplodus_puntazzo=T, Diplodus_sargus=T, Diplodus_vulgaris=T,
  Epinephelus_aeneus=T, Epinephelus_costae=T, Epinephelus_marginatus=T, Liza_aurata=T, Mullus_surmuletus=T,
  Muraena_helena=T, Mycteroperca_rubra=T, Oblada_melanura=T, Pagrus_pagrus=T, Sarpa_salpa=T,
  Serranus_cabrilla=T, Serranus_scriba=T, Sparisoma_cretense=T, Symphodus_roissali=T, Symphodus_tinca=T,
  Thalassoma_pavo=T, Xyrichtys_novacula=T,
  Atherinomorus_forskalii=F, Cheilodipterus_novemstriatus=F, Cryptocentrus_steinhardti=F,
  Fistularia_commersonii=F, Parupeneus_forsskali=F, Pempheris_rhomboidea=F, Pteragogus_trispilus=F,
  Pterois_miles=F, Sargocentron_rubrum=F, Scarus_ghobban=F, Siganus_luridus=F, Siganus_rivulatus=F,
  Stephanolepis_diaspros=F, Torquigener_hypselogeneion=F, Vanderhorstia_mertensi=F)
EXCL_NIS <- c("Coris_julis","Thalassoma_pavo","Serranus_scriba","Caranx_crysos","Scarus_ghobban",
              "Cryptocentrus_steinhardti","Pteragogus_trispilus","Cheilodipterus_novemstriatus")

man <- read_excel(file.path(ROOT, "data/transectData.xlsx"))
meta <- man[, 1:17] %>% rename(videoname = Videoname)
man <- man[, -2:-17]; man <- man[, -ncol(man)]
names(man) <- gsub(" ", "_", names(man)); names(man)[names(man) == "Videoname"] <- "videoname"
ai <- read.csv(file.path(ROOT, "data/nheuristic_combined_all_classes.csv"))
names(ai)[names(ai) == "Signaus_luridus"] <- "Siganus_luridus"
names(ai)[names(ai) == "Epinephelus_costea"] <- "Epinephelus_costae"
names(ai)[names(ai) == "Torquigener_flavimaculosus"] <- "Torquigener_hypselogeneion"
ai <- subset(ai, videoname != "transect_20241106_PM2_GP4")

common <- setdiff(intersect(names(man), names(ai)), EXCL_NIS)
sp <- setdiff(common, "videoname")
cat("NIS analysis — species retained (", length(sp), "):\n"); print(sp)
cat("Of which NIS:", paste(sp[!native_status[sp]], collapse = ", "), "\n")
cat("Of which native:", paste(sp[native_status[sp]], collapse = ", "), "\n")

nis_pct <- function(df) {
  df[is.na(df)] <- 0
  nat <- rowSums(df[, sp[native_status[sp]], drop = FALSE])
  nis <- rowSums(df[, sp[!native_status[sp]], drop = FALSE])
  data.frame(videoname = df$videoname, nis = nis, native = nat, pct = 100 * nis / (nis + nat))
}
w <- inner_join(nis_pct(man[, c("videoname", sp)]), nis_pct(ai[, c("videoname", sp)]),
                by = "videoname", suffix = c("_man", "_ai"))
cat("\nTransects paired:", nrow(w), "| with undefined % (0 fish of retained taxa):",
    sum(is.na(w$pct_man) | is.na(w$pct_ai)), "\n")
# Revision rule (decided 2026-12-04): a transect where the AI detected none of the analysed species is a
# detection failure, not a missing value -> AI NIS % = 0 (no NIS detected), kept in the analysis.
fix0 <- is.na(w$pct_ai) & !is.na(w$pct_man)
if (any(fix0)) cat("AI detected no analysed fish -> AI NIS % set to 0 for:", paste(w$videoname[fix0], collapse = ", "), "\n")
w$pct_ai[fix0] <- 0
w <- w %>% filter(!is.na(pct_man), !is.na(pct_ai)) %>% left_join(meta[, c("videoname", "Site", "ID")], by = "videoname")

cat("\nReproduction check vs manuscript: Pearson r =", round(cor(w$pct_ai, w$pct_man), 3), "(paper: 0.78)\n")
cat("Published script used paired = FALSE; correct paired results below.\n")
results$nis <- report(w$pct_ai, w$pct_man, "NIS percentage per transect", "percentage points")
ba_plot(w$pct_ai, w$pct_man, "NIS (%)", "BA_NIS_percentage.pdf")

# Totals (individuals) — for the "8% underestimate" statement in the conclusion
cat("\nTotal individuals of retained taxa — Manual: NIS", sum(w$nis_man), "native", sum(w$native_man),
    "| AI: NIS", sum(w$nis_ai), "native", sum(w$native_ai), "\n")
cat("Pooled NIS % — Manual:", round(100 * sum(w$nis_man) / sum(w$nis_man + w$native_man), 1),
    " AI:", round(100 * sum(w$nis_ai) / sum(w$nis_ai + w$native_ai), 1), "\n")
cat("Mean of per-transect NIS % — Manual:", round(mean(w$pct_man), 1), " AI:", round(mean(w$pct_ai), 1), "\n")

# Mixed model as described in the manuscript + residual diagnostics
long <- bind_rows(
  w %>% transmute(videoname, Site, Method = "Manual", pct = pct_man),
  w %>% transmute(videoname, Site, Method = "AI",     pct = pct_ai)) %>%
  mutate(Method = factor(Method, levels = c("Manual", "AI")))
m1 <- lmer(pct ~ Method * Site + (1 | videoname), data = long)
cat("\n── LMM: pct ~ Method * Site + (1 | Transect) ──\n"); print(anova(m1))
r <- residuals(m1)
cat("Residual Shapiro-Wilk p =", signif(shapiro.test(r)$p.value, 3),
    " | random-effect Shapiro p =", signif(shapiro.test(ranef(m1)$videoname[, 1])$p.value, 3), "\n")
pdf(file.path(OUT, "NIS_LMM_residual_diagnostics.pdf"), width = 9, height = 3.5)
par(mfrow = c(1, 3))
plot(fitted(m1), r, xlab = "Fitted", ylab = "Residual", main = "Residuals vs fitted"); abline(h = 0, lty = 2)
qqnorm(r, main = "Normal Q-Q (residuals)"); qqline(r)
hist(r, main = "Residual distribution", xlab = "Residual")
dev.off()
# Sensitivity: logit-scale / binomial GLMM on counts (bounded proportion)
long_cnt <- bind_rows(
  w %>% transmute(videoname, Site, Method = "Manual", nis = nis_man, nat = native_man),
  w %>% transmute(videoname, Site, Method = "AI",     nis = nis_ai,  nat = native_ai)) %>%
  mutate(Method = factor(Method, levels = c("Manual", "AI")))
g1 <- glmer(cbind(nis, nat) ~ Method + (1 | Site) + (1 | videoname), family = binomial, data = long_cnt)
cat("\n── Sensitivity: binomial GLMM cbind(NIS, native) ~ Method + (1|Site) + (1|Transect) ──\n")
print(summary(g1)$coefficients)
cat("Odds ratio AI vs Manual:", round(exp(fixef(g1)["MethodAI"]), 3), "\n")

# Site-level paired differences (correct pairing by transect)
site_tab <- w %>% group_by(Site) %>%
  summarise(n = n(), man = mean(pct_man), ai = mean(pct_ai),
            diff = mean(pct_ai - pct_man),
            lwr = if (n() > 2) t.test(pct_ai - pct_man)$conf.int[1] else NA,
            upr = if (n() > 2) t.test(pct_ai - pct_man)$conf.int[2] else NA, .groups = "drop")
cat("\nSite-level mean paired difference (AI − Manual, pp):\n"); print(as.data.frame(site_tab), digits = 3)
write.csv(site_tab, file.path(OUT, "NIS_site_differences.csv"), row.names = FALSE)

# =============================================================================
# 2. SHANNON DIVERSITY  (as in 02_shannon_diversity_analysis.R)
# =============================================================================
EXCL_SH <- c("Cryptocentrus steinhardti","Serranus scriba","Coris julis","Caranx crysos","Thalassoma pavo",
             "Cheilodipterus novemstriatus","Scarus ghobban","Pteragogus trispilus","Vanderhorstia mertensi",
             "Lagocephalus suezensis","Xyrichthys novacula")
H <- function(x) { x <- x[x > 0]; if (!length(x)) return(0); p <- x / sum(x); -sum(p * log(p)) }

det <- read.csv(file.path(ROOT, "data/condensedVideoCount.csv"), sep = " ")
names(det)[names(det) == "Torquigener_flavimaculosus"] <- "Torquigener_hypselogeneion"
gt  <- read_excel(file.path(ROOT, "data/transectData.xlsx"))
sp_gt  <- names(gt)[-(1:17)]
sp_det <- names(det)[-1]
cs <- intersect(sp_gt, gsub("_", " ", sp_det))
cs_det <- sp_det[gsub("_", " ", sp_det) %in% cs]
det <- det[, c("file", cs_det)]; names(det) <- c("file", gsub("_", " ", cs_det))
gt  <- gt[, c("Videoname", cs)];  names(gt)[1] <- "file"; gt[is.na(gt)] <- 0
det[, -1][det[, -1] <= 1] <- 0
det <- det[det$file %in% gt$file, ]
keep <- setdiff(cs, EXCL_SH)
cat("\n\nShannon — species retained (", length(keep), "):", paste(keep, collapse = ", "), "\n")

pa <- function(df) { df[, -1] <- (df[, -1] > 0) * 1; df }
s_pub <- inner_join(
  data.frame(file = gt$file,  man = apply(pa(gt)[, keep], 1, H)),
  data.frame(file = det$file, ai  = apply(pa(det)[, keep], 1, H)), by = "file")
cat("NOTE: published H' is computed on presence/absence -> H' = ln(richness).\n")
cat("Check: all(H' == log(S)) for manual:",
    isTRUE(all.equal(s_pub$man, ifelse(rowSums(pa(gt)[, keep]) > 0, log(rowSums(pa(gt)[, keep])), 0))), "\n")
results$sh_pub <- report(s_pub$ai, s_pub$man, "Shannon H' AS PUBLISHED (presence/absence, conf 0.58, n=86)", "H'")
ba_plot(s_pub$ai, s_pub$man, "H' (presence/absence)", "BA_Shannon_published_PA.pdf")

# Abundance-based Shannon: manual counts vs NHeuristic counts, same species set
ai_ab <- read.csv(file.path(ROOT, "data/nheuristic_combined_all_classes.csv"))
names(ai_ab)[names(ai_ab) == "Signaus_luridus"] <- "Siganus_luridus"
names(ai_ab)[names(ai_ab) == "Epinephelus_costea"] <- "Epinephelus_costae"
names(ai_ab)[names(ai_ab) == "Torquigener_flavimaculosus"] <- "Torquigener_hypselogeneion"
names(ai_ab) <- gsub("_", " ", names(ai_ab))
keep_ab <- intersect(keep, names(ai_ab))
cat("\nAbundance Shannon — species available in NHeuristic file:", length(keep_ab), "of", length(keep), "\n")
if (length(setdiff(keep, keep_ab))) cat("  missing:", paste(setdiff(keep, keep_ab), collapse = ", "), "\n")
ai_ab[is.na(ai_ab)] <- 0
s_ab <- inner_join(
  data.frame(file = gt$file, man = apply(gt[, keep_ab], 1, H)),
  data.frame(file = ai_ab$videoname, ai = apply(ai_ab[, keep_ab], 1, H)), by = "file") %>%
  filter(file != "transect_20241106_PM2_GP4")
results$sh_ab <- report(s_ab$ai, s_ab$man, "Shannon H' ABUNDANCE-BASED (NHeuristic counts, night excluded)", "H'")
ba_plot(s_ab$ai, s_ab$man, "H' (abundance)", "BA_Shannon_abundance.pdf")

# Species richness (what the PA-based H' really measures)
S_man <- rowSums(pa(gt)[, keep] ); S_ai <- rowSums(pa(det)[, keep])
s_rich <- inner_join(data.frame(file = gt$file, man = S_man), data.frame(file = det$file, ai = S_ai), by = "file")
results$rich <- report(s_rich$ai, s_rich$man, "Species richness per transect (conf 0.58, >1 frame)", "species")

# =============================================================================
# 3. FOO per species (as in 01_presence_absence_analysis.R) — signed vs absolute
# =============================================================================
# Revision I: Pempheris rhomboidea and Stephanolepis diaspros now included in Fig. 5
EXCL_FOO <- c("Cryptocentrus steinhardti","Cheilodipterus novemstriatus",
              "Pteragogus trispilus","Scarus ghobban","Coris julis",
              "Thalassoma pavo","Serranus scriba","Xyrichthys nocavula","Caranx crysos")
pg <- pa(gt); pd <- pa(det)
pg <- pg[match(pd$file, pg$file), ]
foo <- data.frame(species = cs,
                  manual = 100 * colMeans(pg[, cs]),
                  ai     = 100 * colMeans(pd[, cs])) %>%
  mutate(signed = ai - manual, abs = abs(signed), in_fig5 = !species %in% EXCL_FOO) %>%
  arrange(desc(abs))
cat("\n\nFOO per species (%, n =", nrow(pd), "transects):\n"); print(foo, digits = 3, row.names = FALSE)
f5 <- filter(foo, in_fig5)
cat("\nSpecies in Fig. 5 (n =", nrow(f5), "): mean SIGNED diff =", round(mean(f5$signed), 1),
    "pp; mean ABSOLUTE diff =", round(mean(f5$abs), 1), "pp (paper: 8.4%)\n")
tt <- t.test(f5$signed); cat("95% CI of mean signed diff:", round(tt$conf.int, 1), "pp\n")
cat("Max absolute diff among Fig. 5 species:", round(max(f5$abs), 1), "pp (", f5$species[1], ")\n")
write.csv(foo, file.path(OUT, "FOO_per_species.csv"), row.names = FALSE)

# =============================================================================
# 4. PRESENCE/ABSENCE metrics on the full species × transect grid (Fig. S5, Table S2)
#    Published script's join leaves NA keys after complete() -> 609 cells instead of 688.
# =============================================================================
sp_nat_pa <- c("Chromis chromis","Sparisoma cretense","Epinephelus costae","Epinephelus marginatus",
               "Diplodus sargus","Diplodus vulgaris","Pagrus pagrus","Oblada melanura")
sp_nis_pa <- c("Parupeneus forsskali","Siganus luridus","Siganus rivulatus","Torquigener hypselogeneion",
               "Sargocentron rubrum","Pterois miles","Fistularia commersonii","Stephanolepis diaspros",
               "Pempheris rhomboidea")   # revision: all 9 NIS (P. rhomboidea recorded by neither method -> TN)
pa_metrics <- function(spp, label) {
  g <- as.matrix(pg[, spp]); d <- as.matrix(pd[, spp])
  TP <- sum(g == 1 & d == 1); FP <- sum(g == 0 & d == 1); TN <- sum(g == 0 & d == 0); FN <- sum(g == 1 & d == 0)
  N <- TP + FP + TN + FN; se <- TP / (TP + FN); sp_ <- TN / (TN + FP)
  po <- (TP + TN) / N; pe <- ((TP + FN) * (TP + FP) + (FP + TN) * (FN + TN)) / N^2
  # transect-cluster bootstrap CI for TSS
  bt <- replicate(2000, { i <- sample(nrow(g), replace = TRUE); gg <- g[i, ]; dd <- d[i, ]
    sum(gg & dd) / sum(gg) + sum(!gg & !dd) / sum(!gg) - 1 })
  data.frame(group = label, cells = N, TP, FP, TN, FN, accuracy = po, sensitivity = se, specificity = sp_,
             TSS = se + sp_ - 1, TSS_lwr = quantile(bt, .025), TSS_upr = quantile(bt, .975),
             kappa = (po - pe) / (1 - pe), row.names = NULL)
}
pa_tab <- rbind(pa_metrics(sp_nat_pa, "Native (8 spp)"), pa_metrics(sp_nis_pa, "NIS (9 spp)"),
                pa_metrics(c(sp_nat_pa, sp_nis_pa), "All (17 spp)"))
cat("\n\nPresence/absence (conf 0.58, >1 frame), full grid of 86 transects:\n"); print(pa_tab, digits = 3)
write.csv(pa_tab, file.path(OUT, "presence_absence_metrics_corrected.csv"), row.names = FALSE)

# ── Summary table ─────────────────────────────────────────────────────────────
summ <- bind_rows(lapply(results, as.data.frame))
write.csv(summ, file.path(OUT, "agreement_summary.csv"), row.names = FALSE)
cat("\nWritten:", OUT, "\n")
sink()
