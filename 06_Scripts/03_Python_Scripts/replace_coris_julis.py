import os

# Path to your folder containing YOLO label files
folder_path = "path/to/your/labels"

# Loop through all files in the folder
for filename in os.listdir(folder_path):
    if filename.endswith(".txt"):  # Only process .txt files
        file_path = os.path.join(folder_path, filename)
        
        # Read the content of the file
        with open(file_path, "r") as file:
            lines = file.readlines()
        
        # Replace class '2' with '23' in each line
        new_lines = []
        for line in lines:
            parts = line.strip().split()
            if parts[0] == "2":  # Check if class is 2
                parts[0] = "23"
            new_lines.append(" ".join(parts))
        
        # Write the updated content back to the file
        with open(file_path, "w") as file:
            file.write("\n".join(new_lines) + "\n")

print("Class IDs updated successfully!")

