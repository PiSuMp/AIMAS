import os
import re

def divide_last_number_by_60(folder_path):
    pattern = re.compile(r'^(.*?)(\d+)(\.txt)$')

    for filename in os.listdir(folder_path):
        if filename.endswith('.txt'):
            match = pattern.search(filename)
            if match:
                prefix, number_str, suffix = match.groups()
                new_number = int(number_str) // 60
                new_filename = f"{prefix}{new_number}{suffix}"
                old_path = os.path.join(folder_path, filename)
                new_path = os.path.join(folder_path, new_filename)
                os.rename(old_path, new_path)
                print(f"Renamed: {filename} -> {new_filename}")

# Example usage:
divide_last_number_by_60('./labels')
