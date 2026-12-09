# 05_NIS_percentage_labelled.R - Fig. 6 in the style of the published script (03_NIS_percentage_analysis.R, PLOT 1),
# with the transects where AI and manual disagree completely labelled.
#   Rscript R/05_NIS_percentage_labelled.R      (run from the project root after python/figures/nis_percentage.py;
#   reads outputs/nis_percentage/nis_percentage_per_transect.csv)
suppressPackageStartupMessages({ library(ggplot2) })
VAR <- if (length(commandArgs(TRUE))) commandArgs(TRUE)[1] else "outputs"
d <- read.csv(file.path(VAR, "nis_percentage", "nis_percentage_per_transect.csv"))
names(d)[1] <- "videoname"
d$tid <- sub("^transect_[0-9]+_([^_]+)_(GP[0-9]+)$", "\\1 \\2", d$videoname)   # e.g. "AM2 GP2"
lab <- d$ai_all == 0 | d$man_all < 5
txt <- ifelse(d$ai_all[lab] == 0,
              sprintf("%s %s: manual %d fish, AI none detected", d$Site[lab], d$tid[lab], d$man_all[lab]),
              sprintf("%s %s: manual %d fish, AI %d", d$Site[lab], d$tid[lab], d$man_all[lab], d$ai_all[lab]))
p <- ggplot(d, aes(x = man, y = ai)) +
  geom_abline(intercept = 0, color = "red", linetype = 2, linewidth = 3) +
  geom_point(size = 3.5) +
  annotate("segment", x = 98, y = 3, xend = 84, yend = 16, linewidth = 0.4) +
  annotate("text", x = 83, y = 17, label = paste(txt, collapse = "\n"), hjust = 1, vjust = 0, size = 3.6,
           lineheight = 0.9) +
  labs(x = "Percentage NIS (Manual)", y = "Percentage NIS (AI)") +
  xlim(-0.1, 100.1) + ylim(-0.1, 100.1) +
  theme_bw() +
  theme(text = element_text(size = 20),
        axis.text.x = element_text(angle = 25),
        axis.text.y = element_text(angle = 25))
out <- file.path(VAR, "nis_percentage", "Fig6_NIS_percentage_correlation_labelled")
ggsave(paste0(out, ".pdf"), p, height = 4, width = 8)
ggsave(paste0(out, ".png"), p, height = 4, width = 8, dpi = 300)
