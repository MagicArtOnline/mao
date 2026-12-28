# shellcheck shell=bash disable=SC2034
# Pinned Godot release and its SHA-512 values. Sourced (not executed) by scripts/build-windows.sh and
# tools/ci/fetch-godot.sh, so the version and the hashes live in exactly one place.
# Update GODOT_VERSION and every hash together, from the release's SHA512-SUMS.txt.
GODOT_VERSION="4.8-stable"
GODOT_TEMPLATE_DIR="4.8.stable.mono"   # folder name Godot looks for under export_templates/
BASE_URL="https://github.com/godotengine/godot-builds/releases/download/${GODOT_VERSION}"
# From the release's SHA512-SUMS.txt (fetched 2026-12-27). Update together with GODOT_VERSION.
EDITOR_ZIP="Godot_v${GODOT_VERSION}_mono_linux_x86_64.zip"
EDITOR_SHA512="1f1c74707951bb597000bdeaabf5b2ce3df30db558abb5c6a8acd626893bd2cce17b53bca544e1f5ef7431e24670195220e77c236cf4c6eb84e07b0dd337ca6c"
TEMPLATES_TPZ="Godot_v${GODOT_VERSION}_mono_export_templates.tpz"
TEMPLATES_SHA512="50110c0834c8a5bd183aba85842d6836798084f22f25874d8289f2a4605e2192b732aba35d9298deb46314765f36f8461526fa655f0660fc58495535b130992c"
