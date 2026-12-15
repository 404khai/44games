#!/usr/bin/env bash
# Provision a fresh Ubuntu 24.04 x86_64 cloud machine with the 44games toolchain:
# Godot 4.7.2 (Forward+ / Compatibility), Blender 5.3.1, Graft, and the software
# graphics stack the crew needs to run all three without a GPU.
#
#   scripts/setup-cloud-toolchain.sh              install everything
#   scripts/setup-cloud-toolchain.sh --check       report what is installed
#
# Everything lands under $TOOLCHAIN_ROOT (default: ~/.local/opt/44games-toolchain);
# nothing outside that root and apt is touched. Idempotent: re-running skips what
# already matches the pinned version.
set -euo pipefail

GODOT_VERSION="${GODOT_VERSION:-4.7.2-stable}"
BLENDER_VERSION="${BLENDER_VERSION:-5.3.1}"
GRAFT_VERSION="${GRAFT_VERSION:-0.2.1}"
ROOT="${TOOLCHAIN_ROOT:-$HOME/.local/opt/44games-toolchain}"
BIN="$HOME/.local/bin"

godot_bin() { echo "$ROOT/godot/Godot_v${GODOT_VERSION}_linux.x86_64"; }
blender_bin() { echo "$ROOT/blender/blender-${BLENDER_VERSION}-linux-x64/blender"; }

say() { printf '\n== %s\n' "$*"; }

install_apt() {
	say "apt: software Vulkan (lavapipe), software GL (llvmpipe), Xvfb, FUSE, ffmpeg"
	sudo apt-get update -qq
	# mesa-vulkan-drivers carries lavapipe (VK_ICD lvp_icd), so Godot Forward+ runs in Vulkan
	# on the CPU; libgl1-mesa-dri + libegl-mesa0 carry llvmpipe for the Compatibility renderer
	# and for Blender EEVEE. xvfb gives both engines a window to render into. fuse3 is Graft's
	# Linux transport for virtual grafts; ffmpeg turns captured PNG sequences into clips.
	sudo apt-get install -y --no-install-recommends \
		curl ca-certificates xz-utils unzip \
		mesa-vulkan-drivers vulkan-tools libvulkan1 \
		libgl1-mesa-dri libglx-mesa0 libegl1 libegl-mesa0 libgbm1 mesa-utils \
		xvfb \
		fuse3 \
		ffmpeg
}

install_godot() {
	local bin; bin="$(godot_bin)"
	if [ -x "$bin" ] && "$bin" --version 2>/dev/null | grep -q "${GODOT_VERSION%-stable}"; then
		echo "godot $( "$bin" --version ) already installed"; return
	fi
	say "Godot $GODOT_VERSION (linux x86_64)"
	local url="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip"
	mkdir -p "$ROOT/godot"
	curl -fsSL "$url" -o "$ROOT/godot/godot.zip"
	(cd "$ROOT/godot" && unzip -oq godot.zip && rm godot.zip)
	chmod +x "$bin"
	mkdir -p "$BIN" && ln -sf "$bin" "$BIN/godot"
	"$bin" --version
}

install_blender() {
	local bin; bin="$(blender_bin)"
	if [ -x "$bin" ] && "$bin" --version 2>/dev/null | grep -q "Blender $BLENDER_VERSION"; then
		echo "blender $BLENDER_VERSION already installed"; return
	fi
	say "Blender $BLENDER_VERSION (portable linux x64)"
	local url="https://download.blender.org/release/Blender${BLENDER_VERSION%.*}/blender-${BLENDER_VERSION}-linux-x64.tar.xz"
	mkdir -p "$ROOT/blender"
	curl -fsSL "$url" -o "$ROOT/blender/blender.tar.xz"
	tar xJf "$ROOT/blender/blender.tar.xz" -C "$ROOT/blender"
	rm "$ROOT/blender/blender.tar.xz"
	mkdir -p "$BIN" && ln -sf "$bin" "$BIN/blender"
	"$bin" --version | head -1
}

install_graft() {
	if command -v graft >/dev/null && [ "$(graft --version 2>/dev/null | awk '{print $2}')" = "$GRAFT_VERSION" ]; then
		echo "graft $GRAFT_VERSION already installed"; return
	fi
	say "Graft $GRAFT_VERSION (linux x86_64)"
	local url="https://github.com/404khai/graft/releases/download/v${GRAFT_VERSION}/graft-${GRAFT_VERSION}-x86_64-unknown-linux-gnu.tar.gz"
	mkdir -p "$ROOT/graft"
	curl -fsSL "$url" -o "$ROOT/graft/graft.tar.gz"
	tar xzf "$ROOT/graft/graft.tar.gz" -C "$ROOT/graft" --strip-components=1
	install -m755 "$ROOT/graft/graft" "$ROOT/graft/graftd" "$BIN/"
	graft --version
}

install_display() {
	say "Xvfb on :99 (Godot and Blender need a display for real frames; there is no GPU)"
	mkdir -p "$ROOT"
	cat > "$ROOT/xvfb.sh" <<'XVFB'
#!/usr/bin/env bash
# Start Xvfb :99 if it is not already up, then print the environment it needs.
export DISPLAY="${DISPLAY:-:99}"
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp/xdg}"
mkdir -p "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"
pgrep -f "Xvfb $DISPLAY" >/dev/null || {
	Xvfb "$DISPLAY" -screen 0 1920x1080x24 -nolisten tcp >/var/tmp/xvfb.log 2>&1 &
	sleep 2
}
echo "export DISPLAY=$DISPLAY XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR"
XVFB
	chmod +x "$ROOT/xvfb.sh"
	"$ROOT/xvfb.sh"
}

check() {
	local g b gr
	g="$(godot_bin)"; b="$(blender_bin)"; gr="$(command -v graft || echo "$BIN/graft")"
	printf '%-10s %s\n' godot "$([ -x "$g" ] && "$g" --version || (command -v godot >/dev/null && godot --version) || echo MISSING)"
	printf '%-10s %s\n' blender "$([ -x "$b" ] && "$b" -b --factory-startup --version 2>/dev/null | head -1 || echo MISSING)"
	printf '%-10s %s\n' graft "$([ -x "$gr" ] && "$gr" --version || echo MISSING)"
	printf '%-10s %s\n' vulkan "$(vulkaninfo --summary 2>/dev/null | awk -F'= ' '/deviceName/{print $2; exit}' || echo MISSING)"
	printf '%-10s %s\n' gl "$(DISPLAY=${DISPLAY:-:99} glxinfo -B 2>/dev/null | awk -F': ' '/Device:/{print $2; exit}' || echo MISSING)"
	printf '%-10s %s\n' ffmpeg "$(command -v ffmpeg >/dev/null && ffmpeg -version | head -1 || echo MISSING)"
}

if [ "${1:-}" = "--check" ]; then check; exit 0; fi

install_apt
install_display
install_godot
install_blender
install_graft
check

cat <<EOF

Toolchain ready. Run the project's own checks with:

  export DISPLAY=:99 XDG_RUNTIME_DIR=/tmp/xdg
  game/tests/run_smoke_tests.sh                       # Godot: 164 checks, headless
  godot --path game --write-movie /tmp/out/frame.png \\
        --fixed-fps 30 res://tools/capture.tscn -- \\
        scene=res://scenes/levels/graybox.tscn length=120   # in-engine capture (software Vulkan)
  blender -b art/blender/props/crate_std.blend -o //render_ -f 1  # Cycles CPU still
EOF
