import os

folder_path = "./predictions"  # Replace with the actual path to your folder

# Get a list of all files in the folder
files = os.listdir(folder_path)

# Iterate over each file in the folder
for file_name in files:
    if file_name.endswith(".txt"):
        # Create the new file name by removing the first 9 characters
        new_file_name = file_name[9:]
        
        # Construct the full paths of the original and new files
        original_path = os.path.join(folder_path, file_name)
        new_path = os.path.join(folder_path, new_file_name)
        
        # Rename the file
        os.rename(original_path, new_path)
        
        print(f"Renamed {file_name} to {new_file_name}")
