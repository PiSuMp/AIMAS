import os
import csv
import re

def extract_number(file_path):
    match = re.search(r'(\d+)\.txt$', file_path)
    return int(match.group(1)) if match else None

def process_yolo_label_file(file_path, currentClass):    
    with open(file_path, 'r') as file:
        lines = file.readlines()

    total_number_of_bb = 0
    for line in lines:
        parts = line.split()
        class_label = parts[0]

        if int(class_label) == int(currentClass):
            total_number_of_bb += 1

    return total_number_of_bb

def extract_videoname(file_name):
    parts = file_name.split('_')
    return '_'.join(parts[:4]) if len(parts) >= 3 else parts[0]

def natural_sort_key(s):
    return [int(part) if part.isdigit() else part for part in re.split(r'(\d+)', s)]

def main():
    path_to_folder = "./labels/"
    output_file_path = "./boundingboxes_per_videoname.csv"

    classes = list(range(0, 27))
    combined_data = {}
    max_frames_per_video = {}

    for k in classes:
        videonamePrevious = None
        video_surface_areas = {}

        for root, dirs, files in os.walk(path_to_folder):
            files.sort(key=natural_sort_key)
            for file_name in files:
                if file_name.endswith(".txt"):
                    videoname = extract_videoname(file_name)
                    file_path = os.path.join(root, file_name)
                    videoFrame = extract_number(file_path)

                    if videoname not in video_surface_areas:
                        video_surface_areas[videoname] = []

                    # Update the max frame count for the video
                    if videoname not in max_frames_per_video:
                        max_frames_per_video[videoname] = 0
                    max_frames_per_video[videoname] = max(max_frames_per_video[videoname], videoFrame)

                    # Ensure the list is large enough to include this frame
                    while len(video_surface_areas[videoname]) < videoFrame:
                        video_surface_areas[videoname].append(None)  # Fill with NAs up to current frame

                    # Process current frame
                    surface_area = process_yolo_label_file(file_path, k)
                    video_surface_areas[videoname][videoFrame - 1] = surface_area if surface_area > 0 else 0  # 0 if empty

        for videoname, surface_areas in video_surface_areas.items():
            if videoname not in combined_data:
                combined_data[videoname] = {}
            combined_data[videoname][k] = surface_areas

    # Pad each video's frames to its maximum length
    for videoname, class_data in combined_data.items():
        max_frames = max_frames_per_video[videoname]
        for class_label, surface_areas in class_data.items():
            if len(surface_areas) < max_frames:
                surface_areas.extend([None] * (max_frames - len(surface_areas)))

    # Determine the global maximum frame count across all videos
    global_max_frames = max(max_frames_per_video.values())

    # Writing the combined CSV
    with open(output_file_path, 'w', newline='') as output_file:
        csv_writer = csv.writer(output_file)
        
        # Header row: videoname, class, frame_1, frame_2, ..., frame_N
        header = ["videoname", "class"] + [f"frame_{i}" for i in range(1, global_max_frames + 1)]
        csv_writer.writerow(header)

        # Write rows: one row per class per videoname
        for videoname, class_data in combined_data.items():
            for class_label, surface_areas in class_data.items():
                row = [videoname, class_label] + surface_areas
                csv_writer.writerow(row)

    print(f"Results saved in {output_file_path}.")

if __name__ == "__main__":
    main()