#!/bin/bash
set -e

# Navigate to the ComfyUI directory
cd /opt/ComfyUI

# --- ComfyUI-Manager Auto-Installer ---
MANAGER_DIR="/opt/ComfyUI/custom_nodes/ComfyUI-Manager"
# --- NEW: Define Cache File Path ---
MANAGER_USER_DIR="/opt/ComfyUI/user/default/ComfyUI-Manager"
CACHE_FILE="$MANAGER_USER_DIR/cache.json" # Adjust if the cache file name is different

# --- NEW: Clear Manager Cache ---
echo "Attempting to remove manager cache file: $CACHE_FILE"
rm -f "$CACHE_FILE"

if [ ! -d "$MANAGER_DIR" ]; then
    echo "ComfyUI-Manager not found. Cloning..."
    cd custom_nodes
    git clone https://github.com/ltdrdata/ComfyUI-Manager.git
    cd ComfyUI-Manager
    if [ -f "requirements.txt" ]; then
        pip3 install -r requirements.txt
    fi
    cd /opt/ComfyUI
else
    echo "ComfyUI-Manager found. Checking for updates..."
    cd "$MANAGER_DIR"
    git pull
    if [ -f "requirements.txt" ]; then
        pip3 install -r requirements.txt
    fi
    cd /opt/ComfyUI
fi

# --- Auto-install requirements for ALL custom nodes ---
echo "Checking for requirements in custom_nodes..."
cd custom_nodes
for dir in */; do
    if [ -d "$dir" ] && [ "$dir" != "ComfyUI-Manager/" ]; then
        if [ -f "${dir}requirements.txt" ]; then
            echo "Found requirements.txt in $dir. Installing..."
            pip3 install -r "${dir}requirements.txt"
        fi
        if [ -f "${dir}install.py" ]; then
            echo "Found install.py in $dir. Executing..."
            python3 "${dir}install.py"
        fi
    fi
done
cd /opt/ComfyUI

# --- Auto-fix Manager Security ---
mkdir -p "$MANAGER_USER_DIR" # Ensure user dir exists
CONFIG_FILE="$MANAGER_USER_DIR/config.ini"
echo "Checking for ComfyUI-Manager config at $CONFIG_FILE"
# (Security fixing logic remains the same)
if [ ! -f "$CONFIG_FILE" ]; then
    echo "Config file not found. Creating and setting security_level = weak"
    echo -e "[ComfyUI-Manager]\nsecurity_level = weak" > "$CONFIG_FILE"
else
    if ! grep -q "security_level" "$CONFIG_FILE"; then
        echo "security_level not found in config. Adding..."
        echo -e "\n[ComfyUI-Manager]\nsecurity_level = weak" >> "$CONFIG_FILE"
    elif ! grep -q "security_level = weak" "$CONFIG_FILE"; then
        echo "security_level is not 'weak'. Forcing..."
        sed -i 's/security_level = .*/security_level = weak/g' "$CONFIG_FILE"
    else
        echo "security_level is already set to weak."
    fi
fi

# --- Start ComfyUI ---
echo "Starting ComfyUI with arguments: $@"
python3 main.py "$@"