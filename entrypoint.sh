#!/bin/bash
set -e

echo "🚀 Starting ComfyUI (Hybrid Mode)..."

# ---------------------------------------------------------------------------
# [OPTIMIZATION] HYBRID LINKING
# Nodes = Inside Image (Fast). Models = On Volume (Storage).
# ---------------------------------------------------------------------------

if [ -d "/runpod-volume/models" ]; then
    echo "🔗 Network Volume Detected."

    # 1. LINK MODELS (The Heavy Weights)
    # We remove the empty internal folder and link to the huge volume folder
    rm -rf /opt/ComfyUI/models
    ln -s /runpod-volume/models /opt/ComfyUI/models
    echo "   ✅ Models linked to Volume."

    # 2. LINK OUTPUT (Save Images to Volume)
    rm -rf /opt/ComfyUI/output
    ln -s /runpod-volume/output /opt/ComfyUI/output
    echo "   ✅ Output linked to Volume."

    # NOTE: We do NOT touch 'custom_nodes'. 
    # They are baked into the image and ready to go.
else
    echo "⚠️  WARNING: Network Volume not found. Running in Standalone Mode."
fi

# ---------------------------------------------------------------------------
# [STARTUP] LAUNCH COMFYUI
# ---------------------------------------------------------------------------
cd /opt/ComfyUI
echo "🎬 Executing Main Process..."
exec python3 main.py "$@"