library(readxl)
library(dplyr)
library(tidyr)
library(ggplot2)
library(readr)
library(lubridate)
library(rstudioapi)

#setwd("F:/01_PhD/22_AIMAS/10_Process_Detections/02_Abundance_Counts")
setwd("/mnt/Internal/01_PhD/22_AIMAS/10_Process_Detections/02_Abundance_Counts")

# Get the script's folder
script_dir <- dirname(getSourceEditorContext()$path)

# Go up two levels: from "05_GLM" → "03_Scripts_R" → "MPA_eval"
project_root <- dirname(script_dir)

# Now append "01_Dataset"
dataset_dir <- file.path(project_root, "02_Abundance_Counts")

setwd(dataset_dir)

#Load the manual dataset and prepare it
manual_transectData <- read_excel("Transects_Victor.xlsx")

#Substrate
# Define substrate columns
substrate_cols <- c("Roc", "Blocks_L", "Blocks_S", "Sand", "Posidonias", "Algae", "Cynod", "Halop")
length(unique(manual_transectData$Site))


forSubstrate <- manual_transectData %>%
  rowwise() %>%
  mutate(
    # Create named vector of non-NA substrate values
    sorted_substrates = list(sort(setNames(
      unlist(c_across(all_of(substrate_cols))),
      substrate_cols
    )[!is.na(c_across(all_of(substrate_cols)))], decreasing = TRUE))
  ) %>%
  mutate(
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
  mutate(MainSubstrate = factor(MainSubstrate))




levels(forSubstrate$MainSubstrate)
levels(forSubstrate$MainSubstrate) <- c("Posidonia", "Rocks", "Sand")

substrate_site <- forSubstrate[c("Site","MainSubstrate")]

# Prepare data: count occurrences and calculate proportion
substrate_summary <- substrate_site %>%
  count(Site, MainSubstrate) %>%
  group_by(Site) %>%
  mutate(Proportion = n / sum(n))

# Create pie chart (using bar chart with coord_polar)
ggplot(substrate_summary, aes(x = "", y = Proportion, fill = MainSubstrate)) +
  geom_bar(stat = "identity", width = 1) +
  coord_polar("y") +
  facet_wrap(~ Site) +
  theme_void() +
  theme(
    strip.text = element_text(size = 14),        # Facet strip labels
    legend.title = element_text(size = 14),      # Legend title
    legend.text = element_text(size = 12)        # Legend item labels
  ) +
  labs(fill = "Substrate") +
  scale_fill_manual(values=c('darkgreen', 'darkgrey', 'gold'))

#Save the plot if needed
dev.copy2pdf(file="/mnt/Internal/01_PhD/27_Manuscript_PhD_Thesis/02_Figures/23052025_sites_substrates.pdf", 
             height = 8, width = 10)



