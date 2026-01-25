# ---------------------------------------------------------------------------
# [OPTIMIZATION] SWAPPING BASE IMAGE
# ---------------------------------------------------------------------------
# WAS: nvidia/cuda:12.4.1-devel-ubuntu22.04 (7GB)
# NOW: nvidia/cuda:12.4.1-base-ubuntu22.04  (200MB)
# ---------------------------------------------------------------------------
FROM nvidia/cuda:12.4.1-base-ubuntu22.04

# 2. Environment Setup
ENV DEBIAN_FRONTEND=noninteractive
ENV PYTHONUNBUFFERED=1
ENV PIP_NO_CACHE_DIR=1

WORKDIR /opt/ComfyUI

# 3. System Dependencies
# Since 'base' is empty, we must manually install python and build tools.
RUN apt-get update && apt-get install -y --no-install-recommends \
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

# 4. Clone ComfyUI
RUN git clone https://github.com/comfyanonymous/ComfyUI.git .

# 5. Install PyTorch Nightly
# This brings its own CUDA Runtime, so we don't need the OS to provide it.
RUN pip3 install --upgrade pip setuptools \
 && pip3 install --pre torch torchvision torchaudio --index-url https://download.pytorch.org/whl/nightly/cu128 --no-cache-dir

# 6. Install Requirements
# (Note: 791MB is fine for this step, it looks healthy)
COPY requirements.txt . 
RUN pip3 install -r requirements.txt --no-cache-dir

# 7. Install Common Dependencies
RUN pip3 install opencv-python-headless ffmpeg-python pycairo --no-cache-dir

# 8. Entrypoint
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

# 9. Final Cleanup
RUN apt-get clean && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/* /root/.cache/*

EXPOSE 8188
ENTRYPOINT ["/entrypoint.sh"]
CMD ["--listen"]