library(readxl)
library(dplyr)
library(tidyr)
library(ggplot2)
library(readr)
library(lubridate)
library(tibble)
library(e1071)
library(emmeans)

setwd("F:/01_PhD/22_AIMAS/10_Process_Detections/02_Abundance_Counts")
#setwd("/mnt/Internal/01_PhD/22_AIMAS/10_Process_Detections/02_Abundance_Counts")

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

#automated_transectData <- subset(automated_transectData, select=-Sparisoma_cretense_juvenile)
#automated_transectData <- subset(automated_transectData, select=-Lagocephalus_suezensis)
automated_transectData$Method <- 'AI'

#Exclude the night transect
automated_transectData <- subset(automated_transectData, videoname != 'transect_20241106_PM2_GP4')

#Combine the datasets
combined_transectData <- bind_rows(manual_transectData, automated_transectData)
#combined_transectData <- subset(combined_transectData, select = -c(Coris_julis, Scarus_ghobban))

#replace nas with 0
combined_transectData[is.na(combined_transectData)] <- 0

##Do the calculation for the percentage

names(combined_transectData)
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
                   Torquigener_flavimaculosus = FALSE, 
                   Vanderhorstia_mertensi = FALSE)

native_df <- data.frame(
  species = names(native_status),
  native = as.logical(native_status)
)

# Ensure column names match native_status
species_columns <- names(native_status)

# Calculate native and non-native counts per row
combined_transectData$native_total <- rowSums(combined_transectData[ , species_columns[native_status]], na.rm = TRUE)
combined_transectData$non_native_total <- rowSums(combined_transectData[ , species_columns[!native_status]], na.rm = TRUE)

combined_transectData$percentage <- ((combined_transectData$non_native_total)/(combined_transectData$native_total + combined_transectData$non_native_total)*100)

################################################
################################################
################################################
######Plot the percentage NIS correlation#######
################################################
################################################
################################################

ggplot(data=combined_transectData, aes(x=as.factor(Method), y = percentage)) +
  geom_boxplot()

#Plot the percentage correlation
forCorrelation <- combined_transectData

forCorrelation <- forCorrelation[forCorrelation$videoname %in% forCorrelation$videoname[duplicated(forCorrelation$videoname)], ]

#Do some stats
corrStats <- forCorrelation

corrStats <- corrStats %>%
  dplyr::select(videoname, Method, native_total, non_native_total, percentage) %>%
  pivot_wider(names_from = Method, values_from = percentage)

corrStats <- corrStats %>%
  pivot_longer(
    cols = c(Manual, AI),
    names_to = "Method",
    values_to = "Score"
  )

corrStats <- corrStats %>% drop_na(Score)
corrStats_AI <- subset(corrStats, Method == 'AI')
corrStats_man <- subset(corrStats, Method == 'Manual')

corrStats <- corrStats_man
corrStats$Score_AI <- corrStats_AI$Score
corrStats$Diff <- abs(corrStats$Score-corrStats$Score_AI)

ggplot(corrStats, aes(x = Diff, y = non_native_total )) +
  #geom_abline(intercept = 0, color = "red",linetype=2, size = 3) +
  geom_point(size = 3.5) +
  geom_smooth(method = 'lm', colour='red') +
  labs(x = "Difference Correlation Man vs AI", y = "Number of Non-Native Individuals") +
  theme_bw()+
  theme(text=element_text(size=20), axis.text.x = element_text(angle = 25), axis.text.y = element_text(angle = 25))

ggplot(corrStats, aes(x = Diff, y = native_total )) +
  #geom_abline(intercept = 0, color = "red",linetype=2, size = 3) +
  geom_point(size = 3.5) +
  geom_smooth(method = 'lm', colour='red') +
  labs(x = "Difference Correlation Man vs AI", y = "Number of Native Individuals") +
  theme_bw()+
  theme(text=element_text(size=20), axis.text.x = element_text(angle = 25), axis.text.y = element_text(angle = 25))

cor(corrStats$native_total, corrStats$Diff) # R=-0.05
cor(corrStats$non_native_total, corrStats$Diff) # R=0.30

#For the graph
forCorrelation <- forCorrelation %>%
  dplyr::select(videoname, Method, percentage) %>%
  pivot_wider(names_from = Method, values_from = percentage)

ggplot(forCorrelation, aes(x = Manual, y = AI)) +
  geom_abline(intercept = 0, color = "red",linetype=2, size = 3) +
  geom_point(size = 3.5) +
  #geom_smooth(method = 'lm', colour='blue') +
  labs(x = "Percentage NIS (Manual)", y = "Percentage NIS (AI)") +
  ylim(-0.1,100.1) +
  xlim(-0.1,100.1) +
  theme_bw()+
  theme(text=element_text(size=20), axis.text.x = element_text(angle = 25), axis.text.y = element_text(angle = 25))

#dev.copy2pdf(file="/mnt/Internal/01_PhD/22_AIMAS/10_Process_Detections/02_Abundance_Counts/02_Results/13052025_man_vs_machine.pdf",
#              height = 4, width = 8)


cor.test(forCorrelation$Manual, forCorrelation$AI)
t.test(forCorrelation$Manual, forCorrelation$AI)

# Calculate mean and difference
forCorrelation$mean <- (forCorrelation$Manual + forCorrelation$AI) / 2
forCorrelation$diff <- forCorrelation$Manual - forCorrelation$AI

# Mean difference and limits of agreement
mean_diff <- mean(forCorrelation$diff)
sd_diff <- sd(forCorrelation$diff)
upper_limit <- mean_diff + 1.96 * sd_diff
lower_limit <- mean_diff - 1.96 * sd_diff


ggplot(forCorrelation, aes(x = mean, y = diff)) +
  geom_point(color = "blue", size = 4, alpha = 0.7) +
  geom_hline(yintercept = mean_diff, color = "red", size = 1.5) +
  geom_hline(yintercept = upper_limit, color = "darkgreen", linetype = "dashed", size = 1.5) +
  geom_hline(yintercept = lower_limit, color = "darkgreen", linetype = "dashed", size = 1.5) +
  annotate("rect", xmin = -Inf, xmax = Inf, ymin = lower_limit, ymax = upper_limit, alpha = 0.15, fill = "green") +
  # Math-style text labels
  annotate("text", x = max(forCorrelation$mean), y = mean_diff, 
           label = "Mean", color = "red", hjust = 1.1, vjust = -0.8, size = 6) +
  annotate("text", x = max(forCorrelation$mean), y = upper_limit, 
           label = "Upper Limit", color = "darkgreen", hjust = 1.1, vjust = -0.8, size = 6) +
  annotate("text", x = max(forCorrelation$mean), y = lower_limit, 
           label = "Lower Limit", color = "darkgreen", hjust = 1.1, vjust = 1.3, size = 6) +
  labs(
    x = expression(bar(X) ~ "(Mean of Manual and AI)"),   # math-style x-axis
    y = expression(Delta ~ "(" * Manual - AI * ")")        # math-style y-axis
  ) +
  theme_minimal(base_size = 18) +
  theme(
    plot.title = element_text(face = "bold", hjust = 0.5, size = 24),
    axis.title = element_text(face = "bold", size = 20),
    axis.text = element_text(size = 16)
  )

dev.copy2pdf(file="F:/01_PhD/22_AIMAS/10_Process_Detections/02_Abundance_Counts/02_Results/30102025_bland_altman.pdf",
              height = 4, width = 8)

library(irr)
icc(data.frame(Manual = forCorrelation$Manual, AI = forCorrelation$AI), model = "twoway", type = "agreement")

finalCorrPercentage <- cor(forCorrelation$AI, forCorrelation$Manual, use = "complete.obs", method = "pearson")
pValueCorr <- cor.test(forCorrelation$AI, forCorrelation$Manual, method = "pearson")
print(paste0('Correlation R value of percentage NIS is ', round(finalCorrPercentage, 2)))
print(pValueCorr)



# #Central Limit Theorem (CLT) Trial
{
# hist(forCorrelation$AI, breaks = 20, probability = TRUE, main = "Histogram of AI percentage") #Normal distribution
# hist(forCorrelation$Manual, breaks = 20, probability = TRUE, main = "Histogram of Manual percentage") # right skewed data
# 
# # Set the sample size and number of samples
# sample_size <- 50
# num_samples <- 1000
# 
# # Draw random samples
# samples <- replicate(num_samples, sample(forCorrelation$Manual, size = sample_size,replace = TRUE))
# 
# # Calculate sample means
# sample_means <- colMeans(samples) 
# 
# # FOr sample
# x_bar <- mean(sample_means)
# std <- sd(sample_means)
# 
# print('Sample Mean and Variance')
# print(x_bar)
# print(std**2)
# 
# # For Population
# mu <- mean(forCorrelation$Manual)
# sigma <- sd(forCorrelation$Manual)
# 
# print('Population Mean and Variance')
# print(mu)
# print((sigma**2)/sample_size)
# 
# # Visualize the sample means
# hist(sample_means, breaks = 15, prob = TRUE, main = "Distribution of Sample Means",
#      xlab = "Sample Mean")
# 
# # Distribution Curve
# curve(dnorm(x, mean = x_bar, sd = std), col = "Black", lwd = 2, add = TRUE)
# 
# shapiro.test(sample_means)
# 
# #This is ridiculous....
}




avgData <- subset(combined_transectData, Method == 'AI')
avg_AI <- mean(avgData$percentage)

manualData <- subset(combined_transectData, Method == 'Manual')
avg_Man <- mean(manualData$percentage)

print(paste0('If we just take each transect and take the average, thats what we get AI: ', round(avg_AI,1), ' and Manual: ', round(avg_Man,1)))

# write.csv(combined_transectData,"/mnt/Internal/01_PhD/27_Manuscript_PhD_Thesis/02_Figures/01_AIMAS/manversusmachine.csv", row.names = FALSE)


#DO SOME STATS

#Sites
#Prepare the meta data
metaData <- read_excel("Transects_Victor.xlsx")
metaData <- metaData[,-18:-ncol(metaData)]
names(metaData)[names(metaData) == "Videoname"] <- "videoname"

#Join the metadata with the combined data

metaCombined <- left_join(metaData, combined_transectData, by = 'videoname')

# Take average per site and method
perSite_perMethod <- metaCombined %>%
  group_by(Site, Method) %>%
  dplyr::summarise(mean_average = mean(percentage, na.rm = TRUE))

# Order by mean_average
perSite_perMethod <- perSite_perMethod[order(perSite_perMethod$mean_average),]

metaCombined$MethodCombo <- as.factor(paste0(metaCombined$Site, '_',metaCombined$Method))
  

# Plot
# ggplot(metaCombined, aes(x = reorder(Site, percentage), y = percentage, colour = Site, group = MethodCombo)) +
#   geom_boxplot() +
ggplot(perSite_perMethod, aes(x = reorder(Site, -mean_average), y = mean_average, colour = Method, group = Method)) +  
  geom_point(size = 2.5)+
  geom_line() +
  geom_smooth(method='lm', se=F, size=2) +
  labs(x = "Sites", y = "Average Percentage NIS") +
  theme_bw() +
  theme(text = element_text(size = 20),
        axis.text.x = element_text(angle = 25),
        axis.text.y = element_text(angle = 25)) +
  scale_color_manual(values=c("blue", "orange"))


# Step 1: Sites you want first (in your preferred order)
fixed_order <- c("Pin", "Lim", "Nep")

# Step 2: Get other sites ordered by descending mean_average for Manual method, excluding the fixed ones
manual_order_rest <- perSite_perMethod %>%
  filter(Method == "Manual", !Site %in% fixed_order) %>%
  arrange(desc(mean_average)) %>%
  pull(Site)

# Step 3: Combine fixed_order and rest_order
final_order <- c(fixed_order, manual_order_rest)

#Get the SDs
sd_by_method <- metaCombined %>%
  group_by(Method, Site) %>%
  dplyr::summarise(sd_percentage = sd(percentage, na.rm = TRUE))

# Now join
plot_data <- perSite_perMethod %>%
  left_join(sd_by_method, by = c("Site", "Method"))

# Step 4: Apply this order to your Site factor
plot_data <- plot_data %>%
  dplyr::mutate(Site = factor(Site, levels = final_order))

# Step 5: Plot as before
ggplot(plot_data, aes(x = Site, y = mean_average, fill = Method, group = Method)) +  
  geom_bar(stat = "identity", 
           color = "black", width=0.75,
           position = position_dodge(width = 0.75)) +
  geom_errorbar(aes(
    ymin = pmax(0, mean_average - sd_percentage),  # prevent going below 0
    ymax = pmin(100, mean_average + sd_percentage)  # cap at 100
  ),
  position = position_dodge(width = 0.9),
  width = 0.25
  ) +
  labs(x = "Substrate", y = "Average Percentage NIS") +
  theme_bw() +
  theme(
    text = element_text(size = 20),
    axis.text.x = element_text(angle = 25, hjust = 1),
    axis.text.y = element_text(angle = 25)
  ) +
  scale_fill_manual(values = c("white", "darkgrey"))

# # Step 5: Plot as before
# ggplot(forStatsperSite, aes(x = Site, y = percentage, fill = Method)) +  
#   geom_boxplot(position = position_dodge(width = 0.8)) +
#   labs(x = "Substrate", y = "Average Percentage NIS") +
#   theme_bw() +
#   theme(
#     text = element_text(size = 20),
#     axis.text.x = element_text(angle = 25, hjust = 1),
#     axis.text.y = element_text(angle = 25)
#   ) +
#   scale_fill_manual(values = c("white", "darkgrey"))

# dev.copy2pdf(file="/mnt/Internal/01_PhD/27_Manuscript_PhD_Thesis/02_Figures/20052025_site_specific_differences_turkey.pdf",
#              height = 4, width = 8)


forStatsperSite <- select(metaCombined, c('Site', 'Method', 'percentage'))

# Histogram for all data
ggplot(forStatsperSite, aes(x = percentage)) +
  geom_histogram(bins = 30, fill = "steelblue", color = "white") +
  theme_minimal() +
  labs(title = "Distribution of Percentage")

# Boxplot by Method
ggplot(forStatsperSite, aes(x = Method, y = percentage, fill = Method)) +
  geom_boxplot(outlier.color = "red", alpha = 0.7) +
  theme_minimal()

by(forStatsperSite$percentage, forStatsperSite$Method, skewness)

anova_model <- aov(percentage ~ Method * Site, data = forStatsperSite)
summary(anova_model)

# Simpler model: random intercept only
m1 <- lmer(percentage ~ Method + (1 | Site), data = forStatsperSite)

# Extended model: random intercept + random slope
m2 <- lmer(percentage ~ Method + (1 + Method | Site), data = forStatsperSite)

anova(m1, m2)

site_differences <- forStatsperSite %>%
  group_by(Site, Method) %>%
  summarise(mean_percent = mean(percentage, na.rm = TRUE), .groups = "drop") %>%
  pivot_wider(names_from = Method, values_from = mean_percent) %>%
  mutate(Difference = Manual - AI)

mean(site_differences$Difference)

#















#Substrate
# Define substrate columns
substrate_cols <- c("Roc", "Blocks_L", "Blocks_S", "Sand", "Posidonias", "Algae", "Cynod", "Halop")

forSubstrate <- metaCombined %>%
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

# Take average per susbtrate and method
perSubstrate_perMethod <- forSubstrate %>%
  group_by(MainSubstrate, Method) %>%
  dplyr::summarise(mean_average = mean(percentage, na.rm = TRUE))

levels(perSubstrate_perMethod$MainSubstrate)
levels(perSubstrate_perMethod$MainSubstrate) <- c("Posidonia", "Rocks", "Sand")

forSubstrate$MethodCombo <- as.factor(paste0(forSubstrate$MainSubstrate, '_',forSubstrate$Method))


#Get the SDs
sd_by_substrate <- forSubstrate %>%
  group_by(Method, MainSubstrate) %>%
  dplyr::summarise(sd_percentage = sd(percentage, na.rm = TRUE))

# Now join
plot_data <- perSubstrate_perMethod %>%
  left_join(sd_by_substrate, by = c("MainSubstrate", "Method"))

# Plot
# ggplot(forSubstrate, aes(x = reorder(MainSubstrate, percentage), y = percentage, colour = Site, group = MethodCombo)) +
#   geom_boxplot() +
ggplot(plot_data, aes(x = MainSubstrate, y = mean_average, fill = Method, group = Method)) +  
  geom_bar(stat = "identity", 
           color = "black", width=0.75,
           position = position_dodge(width = 0.75)) +
  geom_errorbar(aes(ymin = mean_average - sd_percentage, ymax = mean_average + sd_percentage),
                position = position_dodge(width = 0.9), width = 0.25) +
  labs(x = "Substrate", y = "Average Percentage NIS") +
  theme_bw() +
  #ylim(-0.1, 100.1) +
  theme(
    text = element_text(size = 20),
    axis.text.x = element_text(angle = 25, hjust = 1),
    axis.text.y = element_text(angle = 25)
  ) +
  scale_fill_manual(values = c("white", "darkgrey"))



#Barplots
# Step 1: Get order of Sites based on descending Manual percentages
manual_order <- perSubstrate_perMethod %>%
  filter(Method == "Manual") %>%
  arrange(desc(mean_average)) %>%
  pull(MainSubstrate)

#Get the SDs
sd_by_substrate <- forSubstrate %>%
  group_by(Method, MainSubstrate) %>%
  dplyr::summarise(sd_percentage = sd(percentage, na.rm = TRUE))

levels(sd_by_substrate$MainSubstrate)
levels(sd_by_substrate$MainSubstrate) <- c("Posidonia", "Rocks", "Sand")


# Now join
plot_data <- perSubstrate_perMethod %>%
  left_join(sd_by_substrate, by = c("MainSubstrate", "Method"))

# Step 2: Set Site factor levels across the whole dataset using that order
plot_data <- plot_data %>%
  dplyr::mutate(MainSubstrate = factor(MainSubstrate, levels = manual_order))

ggplot(plot_data, aes(x = MainSubstrate, y = mean_average, fill = Method, group = Method)) +  
  geom_bar(stat = "identity", position = position_dodge(width = 0.9), color = "black") +
  geom_errorbar(aes(
    ymin = pmax(0, mean_average - sd_percentage),  # prevent going below 0
    ymax = pmin(100, mean_average + sd_percentage)  # cap at 100
  ),
  position = position_dodge(width = 0.9),
  width = 0.25
  ) +
  labs(x = "Substrate", y = "Average Percentage NIS") +
  theme_bw() +
  theme(
    text = element_text(size = 20),
    axis.text.x = element_text(angle = 25, hjust = 1),
    axis.text.y = element_text(angle = 25)
  ) +
  scale_fill_manual(values = c("white", "darkgrey"))

#dev.copy2pdf(file="/mnt/Internal/01_PhD/27_Manuscript_PhD_Thesis/02_Figures/20052025_substrate_specific_differences_turkey.pdf",
#             height = 6, width = 6)


forStatsperSubstrate <- select(forSubstrate, c('MainSubstrate', 'Method', 'percentage'))

# Simpler model: random intercept only
m1 <- lmer(percentage ~ Method + (1 | MainSubstrate), data = forStatsperSubstrate)
summary(m1)

# Extended model: random intercept + random slope
m2 <- lmer(percentage ~ Method + (1 + Method | MainSubstrate), data = forStatsperSubstrate)

anova(m1, m2)

site_differences <- forStatsperSite %>%
  group_by(Site, Method) %>%
  summarise(mean_percent = mean(percentage, na.rm = TRUE), .groups = "drop") %>%
  pivot_wider(names_from = Method, values_from = mean_percent) %>%
  mutate(Difference = Manual - AI)

mean(site_differences$Difference)









#Morning/Afternoon
# Take average per time of the day and method
perTime_perMethod <- metaCombined %>%
  group_by(`Time of day`, Method) %>%
  dplyr::summarise(mean_average = mean(percentage, na.rm = TRUE))

perTime_perMethod$`Time of day` <- as.factor(perTime_perMethod$`Time of day`)

# Plot
ggplot(perTime_perMethod, aes(x = reorder(`Time of day`, -mean_average), y = mean_average, colour = Method, group = Method)) +  
  geom_point(size = 2.5) +
  geom_line() +
  geom_smooth(method='lm', position = "identity",stat = "smooth") +
  labs(x = "Sites", y = "Average Percentage NIS") +
  theme_bw() +
  theme(text = element_text(size = 20),
        axis.text.x = element_text(angle = 25),
        axis.text.y = element_text(angle = 25)) +
  scale_fill_manual(values=c("black", "darkgrey"))

# Date
# Take average per time of the day and method
perDate_perMethod <- metaCombined %>%
  group_by(Date, Method) %>%
  dplyr::summarise(mean_average = mean(percentage, na.rm = TRUE))

perDate_perMethod$Date <- as.Date(perDate_perMethod$Date)

# Plot
ggplot(perDate_perMethod, aes(x = Date, y = mean_average, colour = Method, group = Method)) +  
  geom_point(size = 2.5) +
  geom_line() +
  geom_smooth(method='lm', position = "identity",stat = "smooth") +
  labs(x = "Sites", y = "Average Percentage NIS") +
  theme_bw() +
  theme(text = element_text(size = 20),
        axis.text.x = element_text(angle = 25),
        axis.text.y = element_text(angle = 25)) +
  scale_fill_manual(values=c("black", "darkgrey"))


# ################################################
# ################################################
# ################################################
# ########Plot the total NIS correlation##########
# ################################################
# ################################################
# ################################################
# 
# forCorrelation <- combined_transectData
# 
# forCorrelation <- forCorrelation[forCorrelation$videoname %in% forCorrelation$videoname[duplicated(forCorrelation$videoname)], ]
# 
# forCorrelation <- forCorrelation %>%
#   select(videoname, Method, non_native_total) %>%
#   pivot_wider(names_from = Method, values_from = non_native_total)
# 
# ggplot(forCorrelation, aes(x = AI, y = Manual)) +
#   geom_point(size = 3) +
#   geom_abline(intercept = 0, color = "red",linetype=2, size = 3) +
#   labs(x = "Total NIS (AI)", y = "Total NIS (Manual)") +
#   ylim(-0.1,max(forCorrelation$Manual)+0.1) +
#   xlim(-0.1,max(forCorrelation$Manual)+0.1) +
#   theme_bw()+
#   theme(text=element_text(size=20), axis.text.x = element_text(angle = 25), axis.text.y = element_text(angle = 25))
# 
# finalCorrPercentage <- cor(forCorrelation$Manual, forCorrelation$AI, use = "complete.obs")
# print(paste0('Correlation R value of total NIS is ', round(finalCorrPercentage, 2)))




################################################
################################################
################################################
########Plot the total NIS correlation##########
################################################
################################################
################################################

forProportions <- combined_transectData

forProportions <- forProportions[forProportions$videoname %in% forProportions$videoname[duplicated(forProportions$videoname)], ]

forProportions_AI <- subset(forProportions, Method == 'AI')
forProportions_AI <- as.data.frame(colSums(Filter(is.numeric, forProportions_AI)))
colnames(forProportions_AI) <- c('value')
forProportions_AI <- tibble::rownames_to_column(forProportions_AI, "species")
forProportions_AI[forProportions_AI==0] <- NA
forProportions_AI <- drop_na(forProportions_AI)

forProportions_AI <- forProportions_AI[1:(nrow(forProportions_AI)-3),]

# Compute the position of labels
forProportions_AI <- forProportions_AI %>% 
  arrange(desc(species)) %>%
  dplyr::mutate(prop = value / sum(forProportions_AI$value) *100) %>%
  dplyr::mutate(ypos = cumsum(prop)- 0.5*prop )


ggplot(forProportions_AI, aes(x = "", y = prop, fill = species)) +
  geom_bar(stat = "identity", width = 1) +
  coord_polar("y") +
  labs(fill = "Native") +
  theme_void() + 
  theme(legend.position="none") +
  geom_text(aes(y = ypos, label = species), color = "white", size=4)
  
  
  
  
  
forProportions_Manual <- subset(forProportions, Method == 'Manual')
forProportions_Manual <- as.data.frame(colSums(Filter(is.numeric, forProportions_Manual)))
colnames(forProportions_Manual) <- c('value')
forProportions_Manual <- tibble::rownames_to_column(forProportions_Manual, "species")
forProportions_Manual[forProportions_Manual==0] <- NA
forProportions_Manual <- drop_na(forProportions_Manual)
forProportions_Manual <- forProportions_Manual[1:(nrow(forProportions_Manual)-3),]




# Compute the position of labels
forProportions_Manual <- forProportions_Manual %>% 
  arrange(desc(species)) %>%
  dplyr::mutate(prop = value / sum(forProportions_Manual$value) *100) %>%
  dplyr::mutate(ypos = cumsum(prop)- 0.5*prop )


ggplot(forProportions_Manual, aes(x = "", y = prop, fill = species)) +
  geom_bar(stat = "identity", width = 1) +
  coord_polar("y") +
  labs(fill = "Native") +
  theme_void() + 
  theme(legend.position="none") +
  geom_text(aes(y = ypos, label = species), color = "white", size=4)

# plot_data_Manual <- subset(plot_data, Method == 'Manual')
# plot_data_AI <- subset(plot_data, Method == 'AI')
# 
# print(paste0('Total fish seen by manual observation: ', plot_data_Manual$total[1] + plot_data_Manual$total[2]))
# print(paste0('Total fish seen by AI observation: ', plot_data_AI$total[1] + plot_data_AI$total[2]))

# ggplot(forCorrelation, aes(x = AI, y = Manual)) +
#   geom_point(size = 3) +
#   geom_abline(intercept = 0, color = "red",linetype=2, size = 3) +
#   labs(x = "Total NIS (AI)", y = "Total NIS (Manual)") +
#   ylim(-0.1,max(forCorrelation$Manual)+0.1) +
#   xlim(-0.1,max(forCorrelation$Manual)+0.1) +
#   theme_bw()+
#   theme(text=element_text(size=20), axis.text.x = element_text(angle = 25), axis.text.y = element_text(angle = 25))

finalCorrPercentage <- cor(forCorrelation$Manual, forCorrelation$AI, use = "complete.obs")
print(paste0('Correlation R value of total NIS is ', round(finalCorrPercentage, 2)))







