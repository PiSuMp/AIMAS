library(stringr)
library(readr)
library(ggplot2)
library(SPlit)
library(dplyr)
library(tidyr)
library(dplyr)
library(rstudioapi)

#FUNCTIONS
extractBaseName <- function(filename) {
  # Count the number of underscores
  num_underscores <- gregexpr("_", filename)[[1]]
  
  if (length(num_underscores) == 4) {
    # Case: GH010855_1.txt → Extract "GH010855"
    return(sub("_.*", "", filename))
  } else {
    # Case: GH010855_1_1.txt → Extract "GH010855_1"
    return(sub("(_[^_]*)$", "", filename))
  }
}

#Manipulation to get into the folder fishCount_in_DOV
current_dir <- getSourceEditorContext()$path
parent_dir <- dirname(current_dir)
setwd(parent_dir)


#Save all the different thresholds
incrementStep = 1 #Change the increment step here (default 0.05)

#Load the CSV file
data_frame <- read.table("./summaryVideos.csv", header = FALSE, sep = " ")

colnames(data_frame) <- c('file', 'class', 'x', 'y', 'w', 'h', 'conf')

#data_frame$conf <- 0.8


for(k in 1:incrementStep){
  #~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
  #names <- readLines("/mnt/Internal/01_PhD/22_AIMAS/10_Process_Detections/01_Presence_Absence/class_names.txt")
  names <- readLines("F:/01_PhD/22_AIMAS/10_Process_Detections/01_Presence_Absence/class_names.txt")
  #data_frame <- data_frame[,-1]

  threshold <- 0.7
  
  dataFrameConf <- subset(data_frame, conf >= threshold)
  
  # dataFrameConf_EM <- subset(dataFrameConf, class == 'Epinephelus_marginatus')
  # dataFrameConf_EM <- subset(dataFrameConf_EM, grepl('*GH010855_*', file))
  
  #Drop the Overlaps!
  dataFrameConf <- drop_na(dataFrameConf)
  
  #~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
  videoName <- dataFrameConf$file
  
  clean_name <- sub("(_\\d+)?\\.txt$", "", videoName)
  
  sumVideoName <- list()
  
  for(i in 1:length(clean_name)){
    if(any(sumVideoName %in% clean_name[i]) == FALSE){
      sumVideoName <- append(sumVideoName, clean_name[i])
    }
  }
  
  finalSummary <- data.frame(matrix(ncol = length(names)+1))
  colnames(finalSummary) <- c('file', names)
  
  for(i in 1:length(sumVideoName)){
    currentVideo <- sumVideoName[i]
    
    decider <- grepl("_", currentVideo)
    
    currentData <- dataFrameConf[grep(currentVideo, dataFrameConf$file), ]
    
    currentData$class <- as.factor(currentData$class)
    
    # Count occurrences of each name
    nameCounts <- currentData %>%
      group_by(class) %>%
      summarise(Count = n())
    
    transNameCounts <- as.data.frame(t(nameCounts))
    names <- transNameCounts[1,]
    transNameCounts <- transNameCounts[-1,]
    transNameCounts <- as.matrix(transNameCounts)
    colnames(transNameCounts) <- names
    
    currentVideo <- as.data.frame(currentVideo)
    colnames(currentVideo) <- 'file'
    
    transNameCounts <- cbind(currentVideo, transNameCounts)
    
    finalSummary <- bind_rows(transNameCounts, finalSummary)
  }
  
  finalSummary[is.na(finalSummary)] <- 0
  
  #Delete the last row
  lastLine <- nrow(finalSummary)
  finalSummary <- finalSummary[-lastLine,]
  
  #Save the dataframe in CSV format into the directory
  write.table(finalSummary,file=paste0('./condensedVideoCount', threshold,  '.csv'),col.names = TRUE,row.names = FALSE)
  print(paste0(threshold, ' done!'))
}
