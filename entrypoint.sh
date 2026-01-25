#!/bin/bash
set -e

echo "🚀 Starting ComfyUI Worker..."

# ---------------------------------------------------------------------------
# [OPTIMIZATION] NETWORK VOLUME AUTO-LINKER
# ---------------------------------------------------------------------------

# Check if the RunPod Volume is mounted
if [ -d "/runpod-volume/models" ]; then
    echo "🔗 Network Volume Detected. Switching to 'Hub & Spoke' mode..."

    # 1. LINK MODELS (The 90GB Weights)
    # We delete the empty internal folder and replace it with a link to your Volume
    rm -rf /opt/ComfyUI/models
    ln -s /runpod-volume/models /opt/ComfyUI/models
    echo "   ✅ Models linked."

    # 2. LINK CUSTOM NODES (The Code)
    # We delete the baked nodes folder and link to your 'Master Copy' on the volume
    rm -rf /opt/ComfyUI/custom_nodes
    ln -s /runpod-volume/custom_nodes_storage /opt/ComfyUI/custom_nodes
    echo "   ✅ Custom Nodes linked."

    # 3. LOAD FROZEN LIBRARIES (The Dependencies)
    # Adds your volume's library folder to Python's search path
    export PYTHONPATH="/runpod-volume/custom_nodes_storage/libs:$PYTHONPATH"
    echo "   ✅ Frozen Libraries loaded."

else
    echo "⚠️  WARNING: Network Volume not found at /runpod-volume."
    echo "    If you are running locally, ensure you mounted your local drives."
    echo "    If on RunPod, check your Endpoint configuration."
fi

# ---------------------------------------------------------------------------
# [STARTUP] LAUNCH COMFIUI
# ---------------------------------------------------------------------------

# Navigate to app directory
cd /opt/ComfyUI

# Run ComfyUI
# We use 'exec' so ComfyUI becomes the main process (better for signal handling)
echo "🎬 Executing Main Process..."
exec python3 main.py "$@"