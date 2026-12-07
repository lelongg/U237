#!/usr/bin/env bash
set -euo pipefail

GODOT_VERSION="${GODOT_VERSION:-4.7.1-stable}"
BPY_VERSION="${BPY_VERSION:-5.3.0}"

export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get install -y -q xvfb mesa-vulkan-drivers libgl1-mesa-dri libvulkan1 ffmpeg unzip bc

if ! command -v godot >/dev/null || ! godot --version | grep -q "${GODOT_VERSION%-stable}"; then
  mkdir -p /opt/godot
  curl -fsSL -o /tmp/godot.zip "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip"
  unzip -o -q /tmp/godot.zip -d /opt/godot
  ln -sf "/opt/godot/Godot_v${GODOT_VERSION}_linux.x86_64" /usr/local/bin/godot
  rm /tmp/godot.zip
fi

python3 -c "import bpy" 2>/dev/null || pip install --break-system-packages -q "bpy==${BPY_VERSION}"
python3 -c "import shapely, matplotlib" 2>/dev/null || pip install --break-system-packages -q shapely matplotlib
python3 -c "import skimage, scipy" 2>/dev/null || pip install --break-system-packages -q scikit-image scipy

godot --version
python3 -c "import bpy; print('bpy', bpy.app.version_string)"
