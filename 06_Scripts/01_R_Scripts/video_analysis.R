library(ggplot2)
library(tidyr)
library(readr)
library(rstudioapi)

# Get the script's folder
script_dir <- dirname(getSourceEditorContext()$path)

# Go up two levels: from "05_GLM" → "03_Scripts_R" → "MPA_eval"
project_root <- dirname(script_dir)

#setwd("/mnt/Internal/01_PhD/22_AIMAS/06_Scripts/01_R_Scripts")

bbs <- read.csv(paste0(script_dir, '/boundingboxes_per_videoname.csv'))
names <- read.csv(paste0(script_dir, '/names.txt'), header=FALSE)

# Filter for a specific video
bbs_1video <- subset(bbs, videoname == 'GX010032_Pterois')
bbs_1video <- bbs_1video[1:nrow(bbs_1video),2:ncol(bbs_1video)]

# Reshape the data to long format
data_long <- pivot_longer(bbs_1video, 
                          cols = starts_with("frame_"), 
                          names_to = "frame", 
                          values_to = "count")

# Convert the 'frame' column to numeric (removing "frame_" prefix)
data_long$frame <- as.numeric(gsub("frame_", "", data_long$frame))

# Use the name instead of the class number
for (i in 1:nrow(data_long)) {
  data_long$class_name[i] = names$V1[data_long$class[i]+1]
} 


# Plot using ggplot2 with smoothing
ggplot(data_long, aes(x = frame, y = count, color = as.factor(class_name))) +
  #geom_line() +
  #geom_point() +
  geom_smooth(method = "gam", formula = y ~ s(x, bs = "cs", k = 75), se = FALSE) + #Need to check the formula etc.!!
  labs(title = "Frame Counts by Class",
       x = "Frame",
       y = "Count",
       color = "Class") +
  theme_minimal()

