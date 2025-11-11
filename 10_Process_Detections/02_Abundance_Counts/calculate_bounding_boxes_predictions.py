import os
import csv
import re

def extract_number(file_path):
    match = re.search(r'(\d+)\.txt$', file_path)
    return int(match.group(1)) if match else None

def process_yolo_label_file(file_path, currentClass, confidence_threshold):    
    with open(file_path, 'r') as file:
        lines = file.readlines()

    total_number_of_bb = 0
    for line in lines:
        parts = line.split()
        class_label, confidence = int(parts[0]), float(parts[-1])
        
        if class_label == currentClass and confidence >= confidence_threshold:
            total_number_of_bb += 1

    return total_number_of_bb

def extract_videoname(file_name):
    parts = file_name.split('_')
    return '_'.join(parts[:4]) if len(parts) >= 3 else parts[0]

def natural_sort_key(s):
    return [int(part) if part.isdigit() else part for part in re.split(r'(\d+)', s)]

def main():
    path_to_folder = ('./labels')  # CHANGE HERE

    confidence_threshold = 0.35  # Set confidence threshold here
    confidencePercentage = int(confidence_threshold * 100)

    with open('classes_names.txt', 'r') as f:
        class_names = [line.strip() for line in f if line.strip()]

    num_classes = len(class_names)

    output_file_path = ('./01_Datasets/02_boundingboxes/bounding_boxes_' + str(confidencePercentage) + '/class_')

    #Create folder if needed
    # Check if the directory exists (excluding the 'class_' part)
    dir_to_check = os.path.dirname(output_file_path)
    if not os.path.exists(dir_to_check):
        os.makedirs(dir_to_check)
    
    print(f'Doing {confidencePercentage} right now')

    for k in range(0, num_classes):
        #Workaround to be sure that we do not miss the initialisation frame 
        #Not the best way - improvement later on
        videonamePrevious = 'placeholder_for_first_video_1994'

        video_surface_areas = {}
        for root, dirs, files in os.walk(path_to_folder):
            # Sort files using natural sortingx
            files.sort(key=natural_sort_key)
            for file_name in files:
                if file_name.endswith(".txt"):
                    videoname = extract_videoname(file_name)

                    #Initialisation - set counter to 1
                    if videonamePrevious == 'placeholder_for_first_video_1994':
                        videonamePrevious = videoname

                        file_path = os.path.join(root, file_name)
                        videoFrame = extract_number(file_path)

                        #Create counter for empty/non-existing files
                        counter = 1

                        while videoFrame > counter:
                            if videoname not in video_surface_areas:
                                video_surface_areas[videoname] = []  

                            video_surface_areas[videoname].append(0)
                            counter = counter + 1

                        surface_area = process_yolo_label_file(file_path, k, confidence_threshold)

                        if videoname not in video_surface_areas:
                            video_surface_areas[videoname] = []

                        video_surface_areas[videoname].append(surface_area)

                        counter = counter + 1 

                    #If there is no new video - do not reset counter
                    elif videoname == videonamePrevious:
                        file_path = os.path.join(root, file_name)
                        videoFrame = extract_number(file_path)
                        # print(file_name)
                        # print(videoFrame)

                        while videoFrame > counter:
                            if videoname not in video_surface_areas:
                                video_surface_areas[videoname] = []  

                            video_surface_areas[videoname].append(0)
                            counter = counter + 1

                        surface_area = process_yolo_label_file(file_path, k, confidence_threshold)

                        if videoname not in video_surface_areas:
                            video_surface_areas[videoname] = []

                        video_surface_areas[videoname].append(surface_area)

                        counter = counter + 1                                                        

                    #If there is a new video starting - reset counter to 1
                    elif videoname != videonamePrevious:
                        videonamePrevious = videoname
                        file_path = os.path.join(root, file_name)
                        videoFrame = extract_number(file_path)

                        #Create counter for empty/non-existing files
                        counter = 1

                        while videoFrame > counter:
                            if videoname not in video_surface_areas:
                                video_surface_areas[videoname] = []  

                            video_surface_areas[videoname].append(0)
                            counter = counter + 1

                        surface_area = process_yolo_label_file(file_path, k, confidence_threshold)

                        if videoname not in video_surface_areas:
                            video_surface_areas[videoname] = []

                        video_surface_areas[videoname].append(surface_area)

                        counter = counter + 1 

        # Writing to the CSV file
        with open((output_file_path + str(k) + '.csv'), 'w', newline='') as output_file:
            csv_writer = csv.writer(output_file)
            header = ["videoname"] + [f"frame_{i}" for i in range(1, max(len(sa) for sa in video_surface_areas.values()) + 1)]
            csv_writer.writerow(header)

            for videoname, surface_areas in video_surface_areas.items():
                row = [videoname] + surface_areas + [None] * (len(header) - 1 - len(surface_areas))
                csv_writer.writerow(row)
        print('Class ' + str(k) + ' done!')

    print(f"Test boundingbox calculation completed. Results saved in {output_file_path}.")


if __name__ == "__main__":
    main()