library(readxl)
library(dplyr)
library(ggplot2)
library(readr)

setwd("/mnt/Internal/01_PhD/22_AIMAS/10_Process_Detections/02_Abundance_Counts")

#Load the manual dataset and prepare it
manual_transectData <- read_excel("Transects_Victor.xlsx")
manual_transectData <- manual_transectData[,-2:-17]
manual_transectData <- manual_transectData[,-ncol(manual_transectData)]

# Replace spaces with underscores in column names for the easier conversion with the ML data
names(manual_transectData) <- gsub(" ", "_", names(manual_transectData))
names(manual_transectData)[names(manual_transectData) == "Videoname"] <- "videoname"

manual_transectData$Method <- 'Manual'

#Load the automated dataset and prepare it
automated_transectData <- read.csv("./02_Results/nheuristic_combined_all_classes.csv")

automated_transectData <- subset(automated_transectData, select=-Sparisoma_cretense_juvenile)
automated_transectData <- subset(automated_transectData, select=-Lagocephalus_suezensis)
automated_transectData$Method <- 'AI'

#Combine the datasets
combined_transectData <- bind_rows(manual_transectData, automated_transectData)

#replace nas with 0
combined_transectData[is.na(combined_transectData)] <- 0

#Plot something
ggplot(data=combined_transectData, aes(x=as.factor(Method), y = Coris_julis)) +
  geom_boxplot()












