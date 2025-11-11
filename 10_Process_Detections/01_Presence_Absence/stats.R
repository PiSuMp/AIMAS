# Pivot to wide format: methods as rows, species as columns
library(tidyr)
library(dplyr)
library(ggplot2)
library(tibble)

#FUNCTIONS
{
  #Function to convert counts to presence/absence
  convert_to_presence_absence <- function(data) {
    presence_absence <- data
    presence_absence[, -1][presence_absence[, -1] > 0] <- 1
    return(presence_absence)
  }
  
  # Replace duplicates in the first column with NA
  replace_duplicates_with_na <- function(data) {
    duplicates <- duplicated(data$file)
    data[duplicates, ] <- NA
    return(data)
  }
}

#INITIALISATION / change directories here ect.
{
  #Manipulation to get into the folder autoUC_MedSea
  current_dir <- getwd()
  parent_dir <- dirname(current_dir)
  setwd(parent_dir)
  
  #Get into the correct path
  #setwd("/mnt/Internal/01_PhD/22_AIMAS/10_Process_Detections/01_Presence_Absence")
  setwd("F:/01_PhD/22_AIMAS/10_Process_Detections/01_Presence_Absence")
  
  detections <- read.csv("./condensedVideoCount0.75.csv", sep = " ") 
  
  # Read the files
  groundtruth <- read_excel("Transects_Victor.xlsx")
  
  # Step 1: Get species names (excluding 'file' column)
  species_detections <- names(detections)[-1]  # remove 'file'
  species_groundtruth <- names(groundtruth)[-c(1:17)]  # remove 'file'
  
  # Step 2: Convert detections names to match groundtruth naming (underscores -> spaces)
  species_detections_spaces <- gsub("_", " ", species_detections)
  
  # Step 3: Find overlapping species names
  common_species <- intersect(species_groundtruth, species_detections_spaces)
  
  # Step 4: Subset both dataframes to keep only 'file' + common species
  # For detections, reconvert common_species to underscore style to match detections dataframe names
  
  # Generate mapping dataframe for robust renaming later if needed
  species_mapping <- data.frame(
    detection = species_detections,
    detection_spaces = species_detections_spaces,
    stringsAsFactors = FALSE
  )
  
  # Get detection names corresponding to common_species
  common_species_detections <- species_mapping %>%
    filter(detection_spaces %in% common_species) %>%
    pull(detection)
  
  # Subset detections
  detections <- detections %>%
    select(file, all_of(common_species_detections))
  
  # Subset groundtruth
  groundtruth <- groundtruth %>%
    select(Videoname, Site, ID, all_of(common_species))
  
  names(groundtruth)[names(groundtruth) == 'Videoname'] <- 'file'
  
  #Get MetaData for later
  metaData <- groundtruth[,1:17]
  
  names <- readLines("class_names.txt")
  
  #Get rid of the class that only appear in a certain numnber of frames per video (unlikely to be a fish!)
  minFishCount <- 1
  
  for(i in 1:nrow(detections)){
    for(j in 1:ncol(detections)){
      if(detections[i,j] <= minFishCount){
        detections[i,j] = 0
      }
    }
  }
  
  #Drop the file names that are not in the detections
  for(i in 1:nrow(detections)){
    if (detections$file[i] %in% groundtruth$file) {
      #print(paste0('Groundtruth available for ', detections$file[i]))
    } else{
      #print(paste0('Groundtruth NOT available for ', detections$file[i]))
      detections$file[i] <- NA
    }
  }
  
  #Delete the non existing groundtruth & detection files 
  #This has to be done since we detected on more videos than we have data for
  groundtruth[is.na(groundtruth)] <- 0
  detections <- drop_na(detections)
  
  groundtruth <- groundtruth[-c(2:3)]
  
  # Convert counts to presence/absence for both files
  groundtruth_presence_absence <- convert_to_presence_absence(groundtruth)
  detections_presence_absence <- convert_to_presence_absence(detections)
  
  native_status <- c(Apogon_imberbis = TRUE, Balistes_capriscus = TRUE, Caranx_crysos = TRUE, Chromis_chromis = TRUE, Coris_julis = TRUE, Dentex_dentex = TRUE, Diplodus_annularis = TRUE, Diplodus_puntazzo = TRUE, Diplodus_sargus = TRUE, Diplodus_vulgaris = TRUE, Epinephelus_aeneus = TRUE, Epinephelus_costae = TRUE, Epinephelus_marginatus = TRUE, Liza_aurata = TRUE, Mullus_surmuletus = TRUE, Muraena_helena = TRUE, Mycteroperca_rubra = TRUE, Oblada_melanura = TRUE, Pagrus_pagrus = TRUE, Sarpa_salpa = TRUE, Serranus_cabrilla = TRUE, Serranus_scriba = TRUE, Sparisoma_cretense = TRUE, Symphodus_roissali = TRUE, Symphodus_tinca = TRUE, Thalassoma_pavo = TRUE, Xyrichtys_novacula = TRUE, Atherinomorus_forskalii = FALSE, Cheilodipterus_novemstriatus = FALSE, Cryptocentrus_steinhardti = FALSE, Fistularia_commersonii = FALSE, Parupeneus_forsskali = FALSE, Pempheris_rhomboidea = FALSE, Pteragogus_trispilus = FALSE, Pterois_miles = FALSE, Sargocentron_rubrum = FALSE, Scarus_ghobban = FALSE, Siganus_luridus = FALSE, Siganus_rivulatus = FALSE, Stephanolepis_diaspros = FALSE, Torquigener_flavimaculosus = FALSE, Vanderhorstia_mertensi = FALSE)
}

frequency_gt <- as.data.frame(as.matrix(colSums(groundtruth_presence_absence[ , -1] > 0)))
# Total number of unique transects
n_transects <- nrow(unique(groundtruth_presence_absence))

# Add percentage column
frequency_gt$percentage <- 100 * frequency_gt$V1 / n_transects
colnames(frequency_gt) <- c('frequency', 'percentage')
frequency_gt <- rownames_to_column(frequency_gt, var = "species")

frequency_det <- as.data.frame(as.matrix(colSums(detections_presence_absence[ , -1] > 0)))
# Total number of unique transects
n_transects <- length(unique(detections_presence_absence$file))

# Add percentage column
frequency_det$percentage <- 100 * frequency_det$V1 / n_transects
colnames(frequency_det) <- c('frequency', 'percentage')
frequency_det <- rownames_to_column(frequency_det, var = "species")
frequency_det$species <- gsub("_", " ", frequency_det$species)

# View the result
print(frequency_det)

frequency_det$method <- 'det'
frequency_gt$method <- 'gt'

df_non_native <- rbind(frequency_det, frequency_gt)

# Step 1: Calculate difference per species
# First, reshape the data to wide format to compute the difference
df_wide <- reshape(df_non_native, 
                   idvar = "species", 
                   timevar = "method", 
                   direction = "wide")

# Step 2: Calculate absolute difference
df_wide$diff <- abs(df_wide$percentage.det - df_wide$percentage.gt)

# Step 3: Order species by descending difference
ordered_vars <- df_wide$species[order(-df_wide$diff)]

# Step 4: Apply this order to df_non_native
df_non_native$species <- factor(df_non_native$species, levels = ordered_vars)
df_non_native <- df_non_native[order(df_non_native$species, df_non_native$method), ]

# Step 1: Replace spaces with underscores to match the format of native_status
df_non_native$var_key <- gsub(" ", "_", df_non_native$species)

# Step 2: Filter only species with native_status == FALSE
df_non_native <- subset(df_non_native, native_status[var_key] == FALSE)

# Step 3: (Optional) Drop the helper column if no longer needed
df_non_native$var_key <- NULL

# Step 4: View the result or use it in your plot
print(df_non_native)

df_non_native <- subset(df_non_native, species != 'Scarus ghobban') #WORST PERFORMER
df_non_native <- subset(df_non_native, species != 'Cheilodipterus novemstriatus')
df_non_native <- subset(df_non_native, species != 'Stephanolepis diaspros') #2ND WORST PERFORMER
df_non_native <- subset(df_non_native, species != 'Pteragogus trispilus')
df_non_native <- subset(df_non_native, species != 'Cryptocentrus steinhardti') 

# Ensure all combinations exist (fill missing with 0)
wide_df <- df_non_native %>%
  select(species, frequency, method) %>%
  pivot_wider(names_from = species, values_from = frequency, values_fill = 0)

# wide_df now has method as rows and species as columns
print(wide_df)

# Convert to matrix for testing
freq_matrix <- as.matrix(wide_df[,-1])
rownames(freq_matrix) <- wide_df$method

print(freq_matrix)

# Run chi-squared test on 2 x N matrix
chisq_result <- chisq.test(freq_matrix)

print(chisq_result)

freq_matrix_reduced <- freq_matrix[, colSums(freq_matrix) > 0]
chisq_result_reduced <- chisq.test(freq_matrix_reduced)

print(chisq_result_reduced)

# Run fisher test
fisher.test(freq_matrix, simulate.p.value = TRUE, B = 1e6)

# Ensure 'method' is a factor so colors are consistent and ordered
df_non_native$method <- factor(df_non_native$method, levels = c("det", "gt"))

#Normalise up to 100%
df_non_native <- df_non_native %>%
  group_by(method) %>%
  mutate(percentage = percentage / sum(percentage) * 100)

ggplot(df_non_native, aes(x = "", y = percentage, fill = species)) +
  geom_bar(stat = "identity", color = "white") +
  coord_polar(theta = "y") +  # polar coordinates for pie chart
  facet_wrap(~ method) +      # one pie per method
  labs(title = "Species Percentage Composition by Method",
       fill = "Species") +
  theme_void() +             # clean theme without axes
  theme(legend.position = "right")

