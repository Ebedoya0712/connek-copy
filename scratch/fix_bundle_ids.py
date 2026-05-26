import os

replacements = {
    "com.mycompany.connek": "com.connek.app",
    "com.company.connek": "com.connek.app",
    "com.example.connek_frontend": "com.connek.app",
    "group.com.mycompany.connek": "group.com.connek.app",
}

extensions = [".dart", ".yaml", ".kt", ".xml", ".gradle", ".kts", ".plist", ".entitlements", ".pbxproj", ".swift", ".md", ".sh"]

def replace_in_file(file_path):
    try:
        with open(file_path, 'r', encoding='utf-8') as f:
            content = f.read()
        
        new_content = content
        for old, new in replacements.items():
            new_content = new_content.replace(old, new)
        
        if new_content != content:
            with open(file_path, 'w', encoding='utf-8') as f:
                f.write(new_content)
            print(f"Updated: {file_path}")
    except Exception as e:
        print(f"Error processing {file_path}: {e}")

for root, dirs, files in os.walk('.'):
    if '.git' in dirs:
        dirs.remove('.git')
    if '.dart_tool' in dirs:
        dirs.remove('.dart_tool')
    if 'build' in dirs:
        dirs.remove('build')
        
    for file in files:
        if any(file.endswith(ext) for ext in extensions) or file in ['Appfile', 'Fastfile', 'Matchfile']:
            replace_in_file(os.path.join(root, file))
