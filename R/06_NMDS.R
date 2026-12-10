# 06_NMDS.R - Fig. 9: NMDS (Bray-Curtis) of AI vs manual assemblages, PERMDISP, PERMANOVA, Mantel.
#   Follows the co-author's script (V. Raybaud, NMDS_AI_Manual_v2.R): raw abundances, Bray-Curtis, no transformation;
#   PERMDISP on the spatial median with permutations restricted within transects (AI and manual counts of a transect are paired).
#   Rscript R/06_NMDS.R data outputs/nmds study17     (run from the project root; the manuscript uses study17)
#   then: python python/figures/fig9_nmds_plot.py outputs/nmds
suppressPackageStartupMessages({ library(vegan); library(readxl); library(dplyr); library(permute) })
a <- commandArgs(TRUE); DATA <- a[1]; OUT <- a[2]; SET <- if (length(a) > 2) a[3] else "common"
dir.create(OUT, showWarnings = FALSE, recursive = TRUE); set.seed(42)
ai <- read.csv(file.path(DATA, "nheuristic_combined_all_classes.csv"))
names(ai)[names(ai) == "Signaus_luridus"] <- "Siganus_luridus"
names(ai)[names(ai) == "Epinephelus_costea"] <- "Epinephelus_costae"
names(ai)[names(ai) == "Torquigener_flavimaculosus"] <- "Torquigener_hypselogeneion"
man <- read_excel(file.path(DATA, "transectData.xlsx"))
names(man) <- gsub(" ", "_", trimws(names(man))); names(man)[names(man) == "Videoname"] <- "videoname"
STUDY <- c("Chromis_chromis","Diplodus_sargus","Diplodus_vulgaris","Epinephelus_costae","Epinephelus_marginatus",
           "Oblada_melanura","Pagrus_pagrus","Sparisoma_cretense","Fistularia_commersonii","Parupeneus_forsskali",
           "Pempheris_rhomboidea","Pterois_miles","Sargocentron_rubrum","Siganus_luridus","Siganus_rivulatus",
           "Stephanolepis_diaspros","Torquigener_hypselogeneion")
sp <- if (SET == "study17") STUDY else setdiff(intersect(names(ai), names(man)), "videoname")
v  <- intersect(ai$videoname, man$videoname)
A <- as.matrix(ai[match(v, ai$videoname), sp]); M <- as.matrix(sapply(man[match(v, man$videoname), sp], as.numeric))
A[is.na(A)] <- 0; M[is.na(M)] <- 0; rownames(A) <- rownames(M) <- v
keep <- rowSums(A) > 0 & rowSums(M) > 0                      # Bray-Curtis undefined for empty samples
cat("species:", length(sp), "(", SET, ") | transects:", length(v), "| dropped (no fish in AI or manual):",
    paste(v[!keep], collapse = ", "), "\n")
A <- A[keep, ]; M <- M[keep, ]
X <- rbind(A, M); grp <- factor(rep(c("AI", "Manual"), each = nrow(A))); tr <- rep(rownames(A), 2)
d  <- vegdist(X, "bray")                                         # raw abundances
set.seed(42); nm <- metaMDS(d, k = 2, trymax = 200, autotransform = FALSE, trace = 0)
bd <- betadisper(d, grp, type = "median")
set.seed(42); pd <- permutest(bd, permutations = how(nperm = 999, blocks = tr))   # pairs stay together
set.seed(42); mt <- mantel(vegdist(A, "bray"), vegdist(M, "bray"), permutations = 999)
set.seed(42); pm <- adonis2(d ~ grp, permutations = how(nperm = 999, blocks = tr))
cat("NMDS stress:", round(nm$stress, 3), "(raw abundances, Bray-Curtis)\n")
cat("PERMDISP: F =", round(pd$tab$F[1], 3), ", p =", pd$tab$`Pr(>F)`[1], "\n")
cat("Mean distance to median: AI =", round(mean(bd$distances[grp == "AI"]), 3), "| Manual =", round(mean(bd$distances[grp == "Manual"]), 3), "\n")
cat("Mantel (Bray-Curtis AI vs manual): r =", round(mt$statistic, 3), ", p =", mt$signif, "\n")
cat("PERMANOVA method: R2 =", round(pm$R2[1], 3), ", F =", round(pm$F[1], 2), ", p =", pm$`Pr(>F)`[1], "\n")
sc <- data.frame(videoname = rownames(X), method = grp, scores(nm, display = "sites"))
write.csv(sc, file.path(OUT, "nmds_scores.csv"), row.names = FALSE)
writeLines(c(sprintf("species %d (%s); transects %d; dropped: %s", length(sp), SET, sum(keep), paste(v[!keep], collapse=", ")),
             sprintf("stress %.3f", nm$stress), sprintf("PERMDISP F = %.3f, p = %.3f", pd$tab$F[1], pd$tab$`Pr(>F)`[1]),
             sprintf("Mantel r = %.3f, p = %.3f", mt$statistic, mt$signif),
             sprintf("PERMANOVA R2 = %.3f, F = %.2f, p = %.3f", pm$R2[1], pm$F[1], pm$`Pr(>F)`[1])),
           file.path(OUT, "nmds_stats.txt"))
