# 1. Base Image
FROM nvidia/cuda:12.4.1-devel-ubuntu22.04

# 2. Environment Setup
ENV DEBIAN_FRONTEND=noninteractive
ENV PYTHONUNBUFFERED=1
WORKDIR /opt/ComfyUI

# 3. System Dependencies & Python 3.11
# --- UPDATED: Added meson ---
RUN apt-get update && apt-get install -y \
    git \
    python3.11 \
    python3.11-dev \
    python3.11-venv \
    python3-pip \
    wget \
    ffmpeg \
    pkg-config \
    libcairo2-dev \
    build-essential \
    cmake \
    meson \
 && rm -rf /var/lib/apt/lists/* \
 && update-alternatives --install /usr/bin/python3 python3 /usr/bin/python3.11 1

# 4. Clone the LATEST ComfyUI
RUN git clone https://github.com/comfyanonymous/ComfyUI.git .

# 5. CRITICAL: Install PyTorch for RTX 5090
RUN pip3 install --upgrade pip setuptools \
 && pip3 install --pre torch torchvision torchaudio --index-url https://download.pytorch.org/whl/nightly/cu128

# 6. Install ComfyUI's requirements
RUN pip3 install -r requirements.txt

# 7. Install Common Node Dependencies (like opencv, ffmpeg-python)
RUN pip3 install opencv-python-headless ffmpeg-python

# --- NEW STEP 8: Pre-install PyCairo during build ---
# This ensures it builds correctly with system libs available
RUN pip3 install pycairo

# 9. Prepare for the entrypoint script (was step 8)
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

# 10. Expose the port and set the startup command (was step 9)
EXPOSE 8188
ENTRYPOINT ["/entrypoint.sh"]
CMD ["--listen"]