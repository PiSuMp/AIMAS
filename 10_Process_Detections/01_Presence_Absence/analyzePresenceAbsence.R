library(tidyr)
library(ggplot2)
library(reshape2)
library(tibble)
library(dplyr)
library(cowplot)
library(readxl)
library(stringr)
library(ggtext)
#library(vegan)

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

detections <- read.csv("./condensedVideoCount0.7.csv", sep = " ") 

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
  dplyr::select(file, all_of(common_species_detections))

# Subset groundtruth
groundtruth <- groundtruth %>%
  dplyr::select(Videoname, Site, ID, all_of(common_species))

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


metaData_Final <- metaData %>%
  # Extract numeric part from ID (assuming it always starts with "GP")
  mutate(GP_num = as.numeric(str_extract(ID, "\\d+"))) %>%
  
  arrange(Site, GP_num) %>%  # Arrange by Site and numeric GP
  
  group_by(Site) %>%
  dplyr::mutate(Site_n = dplyr::row_number()) %>%
  ungroup() %>%
  
  mutate(Site_n_combined = paste0(Site, " ", Site_n),
         Site_n_combined = factor(Site_n_combined, levels = unique(Site_n_combined))) %>% # Set factor levels to maintain order
  
  dplyr::select(file, Site_n_combined)

names(metaData_Final)[names(metaData_Final) == 'file'] <- 'variable'

print(metaData_Final)

}


#~~~~~~~~~~~~~~~~~~~~~~~~~~
#PLOT per transect! ALL SPECIES
{
  
  native_status <- c(Apogon_imberbis = TRUE, 
                     Balistes_capriscus = TRUE, 
                     Caranx_crysos = TRUE, 
                     Chromis_chromis = TRUE, 
                     Coris_julis = TRUE, 
                     Dentex_dentex = TRUE, 
                     Diplodus_annularis = TRUE, 
                     Diplodus_puntazzo = TRUE, 
                     Diplodus_sargus = TRUE, 
                     Diplodus_vulgaris = TRUE, 
                     Epinephelus_aeneus = TRUE, 
                     Epinephelus_costae = TRUE, 
                     Epinephelus_marginatus = TRUE, 
                     Liza_aurata = TRUE, 
                     Mullus_surmuletus = TRUE, 
                     Muraena_helena = TRUE, 
                     Mycteroperca_rubra = TRUE, 
                     Oblada_melanura = TRUE, 
                     Pagrus_pagrus = TRUE, 
                     Sarpa_salpa = TRUE, 
                     Serranus_cabrilla = TRUE, 
                     Serranus_scriba = TRUE, 
                     Sparisoma_cretense = TRUE, 
                     Symphodus_roissali = TRUE, 
                     Symphodus_tinca = TRUE, 
                     Thalassoma_pavo = TRUE, 
                     Xyrichtys_novacula = TRUE, 
                     Atherinomorus_forskalii = FALSE, 
                     Cheilodipterus_novemstriatus = FALSE, 
                     Cryptocentrus_steinhardti = FALSE, 
                     Fistularia_commersonii = FALSE, 
                     Parupeneus_forsskali = FALSE, 
                     Pempheris_rhomboidea = FALSE, 
                     Pteragogus_trispilus = FALSE, 
                     Pterois_miles = FALSE, 
                     Sargocentron_rubrum = FALSE, 
                     Scarus_ghobban = FALSE, 
                     Siganus_luridus = FALSE, 
                     Siganus_rivulatus = FALSE, 
                     Stephanolepis_diaspros = FALSE, 
                     Torquigener_hypselogeneion = FALSE, 
                     Vanderhorstia_mertensi = FALSE)
  
#Reorder them alphabetically
groundtruth_presence_absence <- groundtruth_presence_absence[order(groundtruth_presence_absence$file, decreasing = TRUE), ]

transGround <- as.data.frame(t(groundtruth_presence_absence))
names(transGround) <- transGround[1,]
transGround <- transGround[-1,]
species <- row.names(transGround)

transGround <- sapply(transGround, as.numeric)
transGround <- as.data.frame(transGround)

transGround <- cbind(species, transGround)
rownames(transGround) <- NULL

#DETECTIONS
transDetection <- as.data.frame(t(detections_presence_absence))

names(transDetection) <- transDetection[1,]
transDetection <- transDetection[-1,]
species <- row.names(transDetection)

transDetection <- sapply(transDetection, as.numeric)
transDetection <- as.data.frame(transDetection)

transDetection <- cbind(species, transDetection)
rownames(transDetection) <- NULL

detectionsMeta <- transDetection
detectionsMetaMelted <- melt(detectionsMeta)
detectionsMetaMelted$species <- gsub("_", " ", detectionsMetaMelted$species)

groundtruthMeta <- transGround

#Setting up Groundtruth
groundtruthMetaMelted <- melt(groundtruthMeta)

for(i in 1:nrow(groundtruthMetaMelted)){
  if(groundtruthMetaMelted$value[i] == 0){
    groundtruthMetaMelted$value[i] = NA
  }
}

groundtruthMetaMelted <- drop_na(groundtruthMetaMelted)

groundtruthMetaMelted <- left_join(metaData_Final, groundtruthMetaMelted)
detectionsMetaMelted <- left_join(metaData_Final, detectionsMetaMelted)

groundtruthMetaMelted_filtered <- groundtruthMetaMelted %>%
  group_by(species) %>%
  filter(sum(value) > 0) %>%
  ungroup()

detectionsMetaMelted_filtered <- detectionsMetaMelted %>%
  group_by(species) %>%
  filter(sum(value) > 0) %>%
  ungroup()

#Get rid of certain species
groundtruthMetaMelted_filtered <- subset(groundtruthMetaMelted_filtered, species != 'Scarus ghobban')
groundtruthMetaMelted_filtered <- subset(groundtruthMetaMelted_filtered, species != 'Coris julis')
groundtruthMetaMelted_filtered <- subset(groundtruthMetaMelted_filtered, species != 'Cryptocentrus steinhardti')

detectionsMetaMelted_filtered <- subset(detectionsMetaMelted_filtered, species != 'Scarus ghobban')
detectionsMetaMelted_filtered <- subset(detectionsMetaMelted_filtered, species != 'Coris julis')
detectionsMetaMelted_filtered <- subset(detectionsMetaMelted_filtered, species != 'Cryptocentrus steinhardti')

#Filter for the Groundtruth
groundtruthMetaMelted_filtered_native <- groundtruthMetaMelted_filtered %>%
  mutate(species_clean = gsub(" ", "_", species)) %>% 
  filter(native_status[species_clean] == TRUE)  # or == FALSE for non-native

groundtruthMetaMelted_filtered_non_native <- groundtruthMetaMelted_filtered %>%
  mutate(species_clean = gsub(" ", "_", species)) %>% 
  filter(native_status[species_clean] == FALSE)  # or == FALSE for non-native

#Filter for the Detections
detectionsMetaMelted_filtered_native <- detectionsMetaMelted_filtered %>%
  mutate(species_clean = gsub(" ", "_", species)) %>% 
  filter(native_status[species_clean] == TRUE)  # or == FALSE for non-native

detectionsMetaMelted_filtered_non_native <- detectionsMetaMelted_filtered %>%
  mutate(species_clean = gsub(" ", "_", species)) %>% 
  filter(native_status[species_clean] == FALSE)  # or == FALSE for non-native


#Plot Species against Transects OVERALL
print(ggplot() +
  #geom_tile(data = detectionsMetaMelted, aes(category, variable, alpha = value*0.4), fill = "yellow") + #Detections
  geom_tile(data = groundtruthMetaMelted_filtered, aes(as.factor(Site_n_combined), species, alpha = value), fill = "red") + #Groundtruth
  geom_tile(data = detectionsMetaMelted_filtered, aes(as.factor(Site_n_combined), species, alpha = value*0.7), fill = "yellow") + #Detections
  coord_equal(expand = 0) +
  theme_bw() +
  theme(axis.text.x = element_text(angle = 45, hjust = 1)) +
  #labs(x = "[Location]_[Substrate]_[depth]_[Site]_[Transect]", y = "Species") +
  guides(alpha = FALSE) +
  scale_alpha_continuous(range = c(0, 1)) + #To make the absent species non coloured! +
  theme(text=element_text(size=20), 
        axis.title.y=element_blank()) + 
  labs(x = ' '))

#Save the plot if needed
dev.copy2pdf(file='26102025_transect_evaluation.pdf', height = 8, width = 20)

#Plot Species against Transects NATIVE
print(ggplot() +
        #geom_tile(data = detectionsMetaMelted, aes(category, variable, alpha = value*0.4), fill = "yellow") + #Detections
        geom_tile(data = groundtruthMetaMelted_filtered_native, aes(as.factor(Site_n_combined), species, alpha = value), fill = "red") + #Groundtruth
        geom_tile(data = detectionsMetaMelted_filtered_native, aes(as.factor(Site_n_combined), species, alpha = value*0.7), fill = "yellow") + #Detections
        coord_equal(expand = 0) +
        theme_bw() +
        theme(axis.text.x = element_text(angle = 45, hjust = 1),
              axis.text.y = element_text(face='italic')) +
        #labs(x = "[Location]_[Substrate]_[depth]_[Site]_[Transect]", y = "Species") +
        guides(alpha = FALSE) +
        scale_alpha_continuous(range = c(0, 1)) + #To make the absent species non coloured! +
        theme(text=element_text(size=20), 
              axis.title.y=element_blank()) + 
        labs(x = ' '))

#Save the plot if needed
dev.copy2pdf(file='26102025_native_transect_evaluation.pdf', height = 8, width = 20)

#Plot Species against Transects NIS
print(ggplot() +
        #geom_tile(data = detectionsMetaMelted, aes(category, variable, alpha = value*0.4), fill = "yellow") + #Detections
        geom_tile(data = groundtruthMetaMelted_filtered_non_native, aes(as.factor(Site_n_combined), species, alpha = value), fill = "red") + #Groundtruth
        geom_tile(data = detectionsMetaMelted_filtered_non_native, aes(as.factor(Site_n_combined), species, alpha = value*0.7), fill = "yellow") + #Detections
        coord_equal(expand = 0) +
        theme_bw() +
        theme(axis.text.x = element_text(angle = 45, hjust = 1),
              axis.text.y = element_text(color = 'red', face='italic')) +
        #labs(x = "[Location]_[Substrate]_[depth]_[Site]_[Transect]", y = "Species") +
        guides(alpha = FALSE) +
        scale_alpha_continuous(range = c(0, 1)) + #To make the absent species non coloured! +
        theme(text=element_text(size=20), 
              axis.title.y=element_blank()) + 
        labs(x = ' '))

#Save the plot if needed
dev.copy2pdf(file='26102025_non_ative_transect_evaluation.pdf', height = 8, width = 20)

}


#~~~~~~~~~~~~~~~~~~~~~~~~~~
#PLOT per transect! SPECIFIC SPECIES
{
  #Reorder them alphabetically
  groundtruth_presence_absence <- groundtruth_presence_absence[order(groundtruth_presence_absence$file, decreasing = TRUE), ]
  
  transGround <- as.data.frame(t(groundtruth_presence_absence))
  names(transGround) <- transGround[1,]
  transGround <- transGround[-1,]
  species <- row.names(transGround)
  
  transGround <- sapply(transGround, as.numeric)
  transGround <- as.data.frame(transGround)
  
  transGround <- cbind(species, transGround)
  rownames(transGround) <- NULL
  
  #DETECTIONS
  transDetection <- as.data.frame(t(detections_presence_absence))
  
  names(transDetection) <- transDetection[1,]
  transDetection <- transDetection[-1,]
  species <- row.names(transDetection)
  
  transDetection <- sapply(transDetection, as.numeric)
  transDetection <- as.data.frame(transDetection)
  
  transDetection <- cbind(species, transDetection)
  rownames(transDetection) <- NULL
  
  detectionsMeta <- transDetection
  detectionsMetaMelted <- melt(detectionsMeta)
  detectionsMetaMelted$species <- gsub("_", " ", detectionsMetaMelted$species)
  
  groundtruthMeta <- transGround
  
  #Setting up Groundtruth
  groundtruthMetaMelted <- melt(groundtruthMeta)
  
  for(i in 1:nrow(groundtruthMetaMelted)){
    if(groundtruthMetaMelted$value[i] == 0){
      groundtruthMetaMelted$value[i] = NA
    }
  }
  
  groundtruthMetaMelted <- drop_na(groundtruthMetaMelted)
  
  groundtruthMetaMelted <- left_join(metaData_Final, groundtruthMetaMelted)
  detectionsMetaMelted <- left_join(metaData_Final, detectionsMetaMelted)
  
  groundtruthMetaMelted_filtered <- groundtruthMetaMelted %>%
    group_by(species) %>%
    filter(sum(value) > 0) %>%
    ungroup()
  
  detectionsMetaMelted_filtered <- detectionsMetaMelted %>%
    group_by(species) %>%
    filter(sum(value) > 0) %>%
    ungroup()
  
  groundtruthMetaMelted_specific <- subset(groundtruthMetaMelted_filtered, species == 'Pterois miles' | 
                                             species == 'Parupeneus forsskali' | 
                                             species == 'Fistularia commersonii' | 
                                             species == 'Siganus rivulatus' |
                                             species == 'Siganus luridus')
  
  detectionsMetaMelted_specific <- subset(detectionsMetaMelted_filtered, species == 'Pterois miles' | 
                                            species == 'Parupeneus forsskali' | 
                                            species == 'Fistularia commersonii' | 
                                            species == 'Siganus rivulatus' |
                                            species == 'Siganus luridus')
  #Plot Species against Transects
  print(ggplot() +
          #geom_tile(data = detectionsMetaMelted, aes(category, variable, alpha = value*0.4), fill = "yellow") + #Detections
          geom_tile(data = groundtruthMetaMelted_specific, aes(as.factor(Site_n_combined), species, alpha = value), fill = "red") + #Groundtruth
          geom_tile(data = detectionsMetaMelted_specific, aes(as.factor(Site_n_combined), species, alpha = value*0.7), fill = "yellow") + #Detections
          coord_equal(expand = 0) +
          theme_bw() +
          theme(axis.text.x = element_text(angle = 45, hjust = 1)) +
          #labs(x = "[Location]_[Substrate]_[depth]_[Site]_[Transect]", y = "Species") +
          guides(alpha = FALSE) +
          scale_alpha_continuous(range = c(0, 1)) + #To make the absent species non coloured! +
          theme(text=element_text(size=20), 
                axis.title.y=element_blank()) + 
          labs(x = ' '))
  
  #Save the plot if needed
  #dev.copy2pdf(file='21022024_transect_evaluation_8.pdf', height = 8, width = 20)
}








#~~~~~~~~~~~~~~~~~~~~~~~~~~
#####PLOT FOR THE SPECIES COMPARISON
{
# Identify native status
native_status <- c(Apogon_imberbis = TRUE, 
                   Balistes_capriscus = TRUE, 
                   Caranx_crysos = TRUE, 
                   Chromis_chromis = TRUE, 
                   Coris_julis = TRUE, 
                   Dentex_dentex = TRUE, 
                   Diplodus_annularis = TRUE, 
                   Diplodus_puntazzo = TRUE, 
                   Diplodus_sargus = TRUE, 
                   Diplodus_vulgaris = TRUE, 
                   Epinephelus_aeneus = TRUE, 
                   Epinephelus_costae = TRUE, 
                   Epinephelus_marginatus = TRUE, 
                   Liza_aurata = TRUE, 
                   Mullus_surmuletus = TRUE, 
                   Muraena_helena = TRUE, 
                   Mycteroperca_rubra = TRUE, 
                   Oblada_melanura = TRUE, 
                   Pagrus_pagrus = TRUE, 
                   Sarpa_salpa = TRUE, 
                   Serranus_cabrilla = TRUE, 
                   Serranus_scriba = TRUE, 
                   Sparisoma_cretense = TRUE, 
                   Symphodus_roissali = TRUE, 
                   Symphodus_tinca = TRUE, 
                   Thalassoma_pavo = TRUE, 
                   Xyrichtys_novacula = TRUE, 
                   Atherinomorus_forskalii = FALSE, 
                   Cheilodipterus_novemstriatus = FALSE, 
                   Cryptocentrus_steinhardti = FALSE, 
                   Fistularia_commersonii = FALSE, 
                   Parupeneus_forsskali = FALSE, 
                   Pempheris_rhomboidea = FALSE, 
                   Pteragogus_trispilus = FALSE, 
                   Pterois_miles = FALSE, 
                   Sargocentron_rubrum = FALSE, 
                   Scarus_ghobban = FALSE, 
                   Siganus_luridus = FALSE, 
                   Siganus_rivulatus = FALSE, 
                   Stephanolepis_diaspros = FALSE, 
                   Torquigener_hypselogeneion = FALSE, 
                   Vanderhorstia_mertensi = FALSE)






#Do the frequency graphs!
# Load libraries
library(dplyr)
library(tidyr)
library(stringr)

# Assuming your dataframes are already loaded as:
# detections_presence_absence
# groundtruth_presence_absence

# 1. Clean column names in groundtruth to match detections
# Replace spaces with underscores for consistency
colnames(groundtruth_presence_absence) <- str_replace_all(colnames(groundtruth_presence_absence), " ", "_")

# 2. Convert to long format for easier summarisation
detections_long <- detections_presence_absence %>%
  pivot_longer(-file, names_to = "species", values_to = "detected")

groundtruth_long <- groundtruth_presence_absence %>%
  pivot_longer(-file, names_to = "species", values_to = "detected")

# 3. Calculate frequency of occurrence (proportion of transects with presence) per species
detections_foo <- detections_long %>%
  dplyr::group_by(species) %>%
  dplyr::summarise(freq_detection = mean(detected, na.rm = TRUE))

groundtruth_foo <- groundtruth_long %>%
  dplyr::group_by(species) %>%
  dplyr::summarise(freq_groundtruth = mean(detected, na.rm = TRUE))

# 4. Combine for comparison
foo_comparison <- detections_foo %>%
  full_join(groundtruth_foo, by = "species") %>%
  replace_na(list(freq_detection = 0, freq_groundtruth = 0))

# 5. Optional: arrange for easy inspection
foo_comparison <- foo_comparison %>%
  arrange(species)

# 1. Prepare data for bar plot for IS
foo_plot_df <- foo_comparison %>%
  pivot_longer(cols = c(freq_detection, freq_groundtruth),
               names_to = "method",
               values_to = "frequency") %>%
  mutate(method = recode(method,
                         freq_detection = "Detection",
                         freq_groundtruth = "Groundtruth"))

# 2. Bar plot
ggplot(foo_plot_df, aes(x = species, y = frequency, fill = method)) +
  geom_bar(stat = "identity", position = "dodge", color = 'black') +
  labs(x = "Species",
       y = "Frequency of Occurrence (Proportion of Transects)",
       title = "Comparison of Frequency of Occurrence between Detection and Groundtruth") +
  theme_minimal() +
  theme(axis.text.x = element_text(angle = 45, hjust = 1),
        legend.title = element_blank()) +
  scale_fill_manual(values = c("Detection" = "darkgrey", "Groundtruth" = "white"))

#Plot NIS
# 1. Convert native_status to a dataframe for joining
native_status_df <- tibble(
  species = names(native_status),
  status = unname(native_status)
)

# 2. Join native status to your FOO comparison
foo_comparison_status <- foo_comparison %>%
  left_join(native_status_df, by = "species")

# 3. Filter to only NIS species (status == FALSE)
foo_comparison_NIS <- foo_comparison_status %>%
  filter(status == FALSE)

# 4. Prepare data for bar plot
foo_plot_df_NIS <- foo_comparison_NIS %>%
  pivot_longer(cols = c(freq_detection, freq_groundtruth),
               names_to = "method",
               values_to = "frequency") %>%
  mutate(method = recode(method,
                         freq_detection = "Detection",
                         freq_groundtruth = "Groundtruth"))


#Prepare the data for final plot!
#Replace _
foo_plot_df_NIS_final <- foo_plot_df_NIS

#Remove unwanted species (discuss!)
foo_plot_df_NIS_final$species <- gsub("_", " ", foo_plot_df_NIS_final$species)
foo_plot_df_NIS_final <- subset(foo_plot_df_NIS_final, species != 'Cryptocentrus steinhardti' &  
                                  species != 'Cheilodipterus novemstriatus' &
                                  species != 'Pempheris rhomboidea' &
                                  species != 'Pteragogus trispilus' &
                                  species != 'Scarus ghobban' &
                                  species != 'Scarus ghobban' &
                                  species != 'Stephanolepis diaspros')


# reorder
foo_ordered <- foo_plot_df_NIS_final %>%
  tidyr::pivot_wider(names_from = method, values_from = frequency) %>%
  mutate(diff = abs(Detection - Groundtruth)) %>%
  arrange(diff)

# Reorder species factor by difference
foo_plot_df_NIS_final$species <- factor(
  foo_plot_df_NIS_final$species,
  levels = foo_ordered$species
)


# Plot
ggplot(foo_plot_df_NIS_final, aes(x = species, y = 100*frequency, fill = method)) +
  geom_bar(stat = "identity", position = "dodge", color = 'black') +
  labs(x = " ",
       y = "Frequency of Occurrence (% of Transects)",
       title = " ") +
  theme_minimal() +
  theme(text=element_text(size=20), axis.text.x = element_text(angle = 45, hjust = 1, 
                                   color = "red", face = "italic"),  # <-- red + italic
        legend.title = element_blank()) +
  scale_fill_manual(values = c("Detection" = "darkgrey", "Groundtruth" = "white"))

}


#PLOT WITH THE IS SPECIES!!
{
  
  #Marked in black!
  
  native_df <- native_status_df
  
  # 1️⃣ Add native info
  foo_plot_df2 <- foo_plot_df %>%
    left_join(native_df, by = "species")
  
  # 2️⃣ Compute absolute error between Detection & Groundtruth
  species_error <- foo_plot_df2 %>%
    tidyr::pivot_wider(names_from = method, values_from = frequency) %>%
    dplyr::mutate(error = abs(Detection - Groundtruth)) %>%
    dplyr::arrange(error)
  
  # 3️⃣ Define correct species order (best first)
  species_order <- species_error$species
  
  # 4️⃣ Prepare data for plotting
  foo_plot_df2 <- foo_plot_df2 %>%
    dplyr::mutate(
      species_clean = gsub("_", " ", species),
      species_label = ifelse(
        status,
        paste0("<span style='color:black'><i>", species_clean, "</i></span>"),
        paste0("<span style='color:red'><i>", species_clean, "</i></span>")
      ),
      # Set factor levels according to species_order (by species, not label)
      species = factor(species, levels = species_order)
    )
  
  # 5️⃣ Plot using species as x, but display label text using ggtext
  foo_plot_df2 <- mutate(foo_plot_df2, method = replace(method, method == "Detection", "AI"))
  foo_plot_df2 <- mutate(foo_plot_df2, method = replace(method, method == "Groundtruth", "Manual"))
  
  foo_plot_df2 <- subset(foo_plot_df2, species != 'Scarus_ghobban')
  foo_plot_df2 <- subset(foo_plot_df2, species != 'Coris_julis')
  foo_plot_df2 <- subset(foo_plot_df2, species != 'Cryptocentrus_steinhardti')
  
  foo_plot_nis <- subset(foo_plot_df2, status == 'FALSE')
  
  ggplot(foo_plot_nis, aes(x = species, y = 100 * frequency, fill = method)) +
    geom_bar(stat = "identity", position = "dodge", color = "black") +
    labs(
      x = NULL,
      y = "Frequency of Occurrence"
    ) +
    theme_minimal() +
    theme(
      text = element_text(size = 20),
      axis.text.x = ggtext::element_markdown(angle = 45, hjust = 1)
    ) +
    scale_fill_manual(values = c("Manual" = "darkgrey", "AI" = "white")) +
    # Replace axis tick labels with colored HTML labels
    scale_x_discrete(labels = setNames(foo_plot_df2$species_label, foo_plot_df2$species))+
    labs(fill = "Method")
  
  dev.copy2pdf(file="./26102025_FOO_Analysis_nis.pdf",
               height = 8, width = 12)
  
  foo_plot_native <- subset(foo_plot_df2, status == 'TRUE')
  
  ggplot(foo_plot_native, aes(x = species, y = 100 * frequency, fill = method)) +
    geom_bar(stat = "identity", position = "dodge", color = "black") +
    labs(
      x = NULL,
      y = "Frequency of Occurrence"
    ) +
    theme_minimal() +
    theme(
      text = element_text(size = 20),
      axis.text.x = ggtext::element_markdown(angle = 45, hjust = 1)
    ) +
    scale_fill_manual(values = c("Manual" = "darkgrey", "AI" = "white")) +
    # Replace axis tick labels with colored HTML labels
    scale_x_discrete(labels = setNames(foo_plot_df2$species_label, foo_plot_df2$species))+
    labs(fill = "Method")
  
  dev.copy2pdf(file="./26102025_FOO_Analysis_native.pdf",
               height = 8, width = 12)
  
}



dev.copy2pdf(file="./26102025_FOO_Analysis.pdf",
             height = 10, width = 12)


#950x750

#For errors
{
  # Calculate difference per species
  diff_per_species <- foo_plot_df2 %>%
    group_by(species) %>%
    summarise(
      diff = abs(frequency[method == "AI"] - frequency[method == "Manual"])
    )
  
  overall_diff <- mean(diff_per_species$diff)
  
  # Print results
  print(paste0('Species: ', diff_per_species$species, ' Differenec in FOO: ', diff_per_species$diff*100))
  print(overall_diff*100)
  
  
}


#For Metrics
{
  isEmptyNumeric <- function(x) {
    is.null(x) || identical(x, numeric(0))
  }
  
  #Delete the non existing groundtruth files
  groundtruth_presence_absence <- drop_na(groundtruth_presence_absence)
  detections_presence_absence <- drop_na(detections_presence_absence)
  
  #Comment if you want all species or only IS or NIS!!!
  # Get the species names with TRUE native status
  columns_to_keep <- intersect(names(native_status[native_status == FALSE]), names(groundtruth_presence_absence))
  # Combine with "file" column
  columns_to_keep <- c("file", columns_to_keep)
  # Subset your dataframe
  groundtruth_presence_absence <- groundtruth_presence_absence[, columns_to_keep]
  
  # Get the species names with TRUE native status
  columns_to_keep <- intersect(names(native_status[native_status == FALSE]), names(detections_presence_absence))
  # Combine with "file" column
  columns_to_keep <- c("file", columns_to_keep)
  # Subset your dataframe
  detections_presence_absence <- detections_presence_absence[, columns_to_keep]
  
  # Replace spaces with underscores to match native_status names
  common_species_clean <- gsub(" ", "_", common_species)
  # Filter for only species in common_species_clean AND native_status == FALSE
  non_native_common_species <- common_species_clean[
    common_species_clean %in% names(native_status[native_status == FALSE])
  ]
  # If you want to convert them back to the original space format:
  common_species <- gsub("_", " ", non_native_common_species)
  
  # groundtruth_presence_absence <- groundtruth_presence_absence %>%
  #   select(Videoname, where(~ any(. != 0)))
  
  detections_presence_absence <- detections_presence_absence %>%
    dplyr::select(file, where(~ any(. != 0)))

  finalAccuracy <- as.data.frame(matrix(1:(nrow(groundtruth_presence_absence)*2), nrow = nrow(groundtruth_presence_absence), ncol = 2))
  colnames(finalAccuracy) <- c('file', 'accuracy')
  
  for(i in 1:nrow(groundtruth_presence_absence)){
    truePositive <- 0
    falsePositive <- 0
    trueNegative <- 0
    falseNegative <- 0
    
    currentVideo <- groundtruth_presence_absence$file[i]
    
    currentCount <- subset(detections_presence_absence, file == currentVideo)
    
    for(j in 1:length(common_species)){
      currentDetection <- subset(detections_presence_absence, file == currentVideo)
      currentManualCount <- subset(groundtruth_presence_absence, file == currentVideo)
      
      names(currentDetection) <- gsub("_", " ", names(currentDetection))
      names(currentManualCount) <- gsub("_", " ", names(currentManualCount))
      
      currentSpecies <- common_species[j]
      currentSpecies <- gsub("_", " ", currentSpecies)
      
      if(isEmptyNumeric(currentDetection[[currentSpecies]]) == TRUE & currentManualCount[[currentSpecies]] == 1){
        falseNegative = falseNegative + 1
      }else if(isEmptyNumeric(currentDetection[[currentSpecies]]) == TRUE & currentManualCount[[currentSpecies]] == 0){
        trueNegative = trueNegative + 1
      }else if(currentDetection[[currentSpecies]] == 1 & currentManualCount[[currentSpecies]] == 1){
        truePositive = truePositive + 1
      }else if(currentDetection[[currentSpecies]] == 0 & currentManualCount[[currentSpecies]] == 1){
        falseNegative = falseNegative + 1
      }else if(currentDetection[[currentSpecies]] == 1 & currentManualCount[[currentSpecies]] == 0){
        falsePositive = falsePositive + 1
      }else if(currentDetection[[currentSpecies]] == 0 & currentManualCount[[currentSpecies]] == 0){
        trueNegative = trueNegative + 1
      }
    }
    
    #Save the metrics
    finalAccuracy$file[i] <- currentVideo
    finalAccuracy$TP[i] <- truePositive
    finalAccuracy$FP[i] <- falsePositive
    finalAccuracy$TN[i] <- trueNegative
    finalAccuracy$FN[i] <- falseNegative
    finalAccuracy$accuracy[i] <- (truePositive + trueNegative) / (truePositive + trueNegative + falsePositive + falseNegative)
    finalAccuracy$sensitivity[i] <- (truePositive) / (truePositive + falseNegative)
    finalAccuracy$specificity[i] <- (trueNegative) / (trueNegative + falsePositive)
    finalAccuracy$detectionAccuracy[i] <- (truePositive) / (truePositive + falsePositive)
    
    UB <- finalAccuracy$accuracy[i] - ((truePositive + falsePositive)*(truePositive + falseNegative) + (falseNegative + trueNegative)*(trueNegative + falsePositive)) / (truePositive + trueNegative + falsePositive + falseNegative)**2
    LB <- 1 - ((truePositive + falsePositive)*(truePositive + falseNegative) + (falseNegative + trueNegative)*(trueNegative + falsePositive)) / (truePositive + trueNegative + falsePositive + falseNegative)**2
    finalAccuracy$KappaStat[i] <- UB / LB
    
    finalAccuracy$TSS[i] <- finalAccuracy$sensitivity[i] + finalAccuracy$specificity[i] - 1
    
  }
  
  finalAccuracy <- left_join(finalAccuracy, groundtruth, by = 'file')[,1:12]
  
  #finalAccuracy <- drop_na(finalAccuracy)
  
  overallAcc <- mean(finalAccuracy$accuracy)
  overallSensitivity <- mean(finalAccuracy$sensitivity)
  overallSpecificity <- mean(finalAccuracy$specificity)
  overallKappaStat <- mean(finalAccuracy$KappaStat)
  overallTSS <- mean(finalAccuracy$TSS)
  
  overallALL <- overallAcc + overallSensitivity + overallSpecificity + overallKappaStat + overallTSS
  
  overallDetectionAccuracy <- mean(finalAccuracy$detectionAccuracy, na.rm = TRUE)
  sumFP <- sum(finalAccuracy$FP)
  sumFN <- sum(finalAccuracy$FN)
  sumTP <- sum(finalAccuracy$TP)
  sumTN <- sum(finalAccuracy$TN)
  
  #Accuracy
  print(paste0('Accuracy: ', round(overallAcc,2), ' Sensitivity: ', round(overallSensitivity,2), ' Specificity: ', round(overallSpecificity,2), ' Kappa Statistic: ', round(overallKappaStat,2), ' TSS: ', round(overallTSS,2), ' ALL: ', round(overallALL,2), '/5'))
  #TP/FP/FN/TN
  print(paste0('TPs: ', round(sumTP), ' FPs: ', round(sumFP), ' TNs: ', round(sumTN), ' FNs: ', round(sumFN)))
}






