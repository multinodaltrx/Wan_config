# 1. Base Image (Tiny & Clean)
FROM nvidia/cuda:12.4.1-base-ubuntu22.04

# 2. Environment Setup
ENV DEBIAN_FRONTEND=noninteractive
ENV PYTHONUNBUFFERED=1
ENV PIP_NO_CACHE_DIR=1
ENV COMFYUI_PATH=/opt/ComfyUI

WORKDIR /opt/ComfyUI

# 3. System Dependencies
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    software-properties-common \
    git \
    python3-pip \
    wget \
    ffmpeg \
    pkg-config \
    libcairo2-dev \
    build-essential \
    cmake \
    meson \
&& add-apt-repository ppa:deadsnakes/ppa \
&& apt-get update && apt-get install -y --no-install-recommends \
    python3.11 \
    python3.11-dev \
    python3.11-venv \
&& rm -rf /var/lib/apt/lists/* \
&& update-alternatives --install /usr/bin/python3 python3 /usr/bin/python3.11 1

# 4. Clone ComfyUI
RUN git clone https://github.com/comfyanonymous/ComfyUI.git .

# 5. Install PyTorch Nightly
RUN pip3 install --upgrade pip setuptools wheel \
&& pip3 install --pre torch torchvision torchaudio \
    --index-url https://download.pytorch.org/whl/nightly/cu128

# 6. Install ComfyUI Requirements (your pinned file)
COPY requirements.txt .
RUN pip3 install -r requirements.txt --no-cache-dir

# 7. Install uv (ComfyUI-Manager uses uv in many setups)
RUN pip3 install --no-cache-dir uv

# ---------------------------------------------------------------------------
# 8. [BAKE IN CUSTOM NODES] - match your desired folder names
# ---------------------------------------------------------------------------
WORKDIR /opt/ComfyUI/custom_nodes

# 8.1 ComfyUI-Manager
RUN git clone https://github.com/Comfy-Org/ComfyUI-Manager.git ComfyUI-Manager

# 8.2 ComfyUI-VideoHelperSuite
RUN git clone https://github.com/Kosinkadink/ComfyUI-VideoHelperSuite.git ComfyUI-VideoHelperSuite

# 8.3 rgthree-comfy
RUN git clone https://github.com/rgthree/rgthree-comfy.git rgthree-comfy

# 8.4 ComfyUI-S3-IO (assuming you meant ComfyS3 but want the folder named like your screenshot)
RUN git clone https://github.com/TemryL/ComfyS3.git ComfyUI-S3-IO

# 8.5 ComfyUI-WanVideoWrapper
RUN git clone https://github.com/kijai/ComfyUI-WanVideoWrapper.git ComfyUI-WanVideoWrapper

# ---------------------------------------------------------------------------
# 9. Install dependencies for ALL baked custom nodes that have requirements.txt
# ---------------------------------------------------------------------------
WORKDIR /opt/ComfyUI
RUN bash -lc '\
  for d in /opt/ComfyUI/custom_nodes/*; do \
    if [ -f "$d/requirements.txt" ]; then \
      echo "Installing deps for: $d"; \
      python3 -m uv pip install -r "$d/requirements.txt"; \
    fi; \
  done'

# 10. Install your common deps
RUN pip3 install opencv-python-headless ffmpeg-python pycairo --no-cache-dir

# 11. Entrypoint
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

# 12. Final Cleanup
RUN apt-get clean && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/* /root/.cache/*

EXPOSE 8188
ENTRYPOINT ["/entrypoint.sh"]
CMD ["--listen"]
 