#!/usr/bin/env bash
# Software graphics for a machine with no GPU and no root.
#
# It starts a virtual X display (Xvfb) and points Godot at Mesa's CPU drivers:
#   * Vulkan -> lavapipe (lvp_icd.json), the CPU Vulkan driver
#   * OpenGL -> llvmpipe (swrast_dri.so), the CPU OpenGL driver
#
# The packages are unpacked under tools/gfxroot by the setup commands in
# docs/agent/GODOT_NOTES.md; nothing here edits the system.
#
# Usage:
#   source tools/softgfx.sh            # set the variables in this shell
#   tools/softgfx.sh --start           # also start Xvfb on :99
#   DISPLAY=:99 godot --path . --quit  # then run Godot
set -uo pipefail

ROOT="${HOME}/tools/gfxroot"
XLIB="${HOME}/tools/xlibs/usr/lib/x86_64-linux-gnu"
DISPLAY_NUM="${SOFTGFX_DISPLAY:-:99}"

export PATH="${ROOT}/usr/bin:${HOME}/.local/bin:${PATH}"
export LD_LIBRARY_PATH="${ROOT}/usr/lib/x86_64-linux-gnu:${XLIB}:${LD_LIBRARY_PATH:-}"
export VK_ICD_FILENAMES="${ROOT}/usr/share/vulkan/icd.d/lvp_icd.json"
# Mesa's OpenGL driver search path: llvmpipe is swrast_dri.so.
export LIBGL_DRIVERS_PATH="${ROOT}/usr/lib/x86_64-linux-gnu/dri"
export MESA_LOADER_DRIVER_OVERRIDE="${MESA_LOADER_DRIVER_OVERRIDE:-llvmpipe}"
export GALLIUM_DRIVER="${GALLIUM_DRIVER:-llvmpipe}"
# The software rasteriser is slow and single-threaded enough without vsync.
export LP_NUM_THREADS="${LP_NUM_THREADS:-$(nproc)}"
export XKB_CONFIG_ROOT="${ROOT}/usr/share/X11/xkb"
export DISPLAY="${DISPLAY_NUM}"

# Xvfb calls /usr/bin/xkbcomp by an absolute path, and that file cannot be
# installed without root. A user namespace with an overlay over /usr/bin lets
# us drop our own xkbcomp in, for this display only.
start_display() {
	if pgrep -f "Xvfb ${DISPLAY_NUM}" >/dev/null 2>&1; then
		return 0
	fi
	local script="${TMPDIR:-/tmp}/softgfx-xvfb-${DISPLAY_NUM#:}.sh"
	cat >"${script}" <<XVFB
set -e
mkdir -p /tmp/softgfx-ovl-${DISPLAY_NUM#:}/upper /tmp/softgfx-ovl-${DISPLAY_NUM#:}/work
mount -t overlay overlay -o lowerdir=/usr/bin,upperdir=/tmp/softgfx-ovl-${DISPLAY_NUM#:}/upper,workdir=/tmp/softgfx-ovl-${DISPLAY_NUM#:}/work /usr/bin
cp "${ROOT}/usr/bin/xkbcomp" /usr/bin/xkbcomp
exec "${ROOT}/usr/bin/Xvfb" "${DISPLAY_NUM}" -screen 0 1280x720x24 -xkbdir "${ROOT}/usr/share/X11/xkb" +extension GLX -nolisten tcp
XVFB
	unshare -rm /bin/sh "${script}" >"${TMPDIR:-/tmp}/softgfx-xvfb.log" 2>&1 &
	sleep 3
}

if [ "${1:-}" = "--start" ]; then
	start_display
fi

if [ "${BASH_SOURCE[0]}" = "${0}" ] && [ "${1:-}" != "--start" ]; then
	printf 'PATH=%s\nVK_ICD_FILENAMES=%s\nDISPLAY=%s\n' "$PATH" "$VK_ICD_FILENAMES" "$DISPLAY"
fi
