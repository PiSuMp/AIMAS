import os
import re

folder_path = "./labels"  # Replace with the actual path to your folder

# Get a list of all files in the folder
files = os.listdir(folder_path)

for file_name in files:
    if file_name.endswith(".txt"):
        # Step 1: Remove the first 9 characters
        trimmed_name = file_name

        # Step 2: Find the last number in the filename using regex
        match = re.search(r'(\d+)(?=\.txt$)', trimmed_name)
        if match:
            original_number = int(match.group(1))
            new_number = original_number // 60  # Integer division

            # Step 3: Replace the number with the divided result
            new_file_name = re.sub(r'(\d+)(?=\.txt$)', str(new_number), trimmed_name)

            # Step 4: Rename the file
            original_path = os.path.join(folder_path, file_name)
            new_path = os.path.join(folder_path, new_file_name)

            os.rename(original_path, new_path)
            print(f"Renamed {file_name} to {new_file_name}")
        else:
            print(f"No number found to convert in file: {file_name}")
