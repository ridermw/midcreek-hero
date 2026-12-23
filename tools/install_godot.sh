#!/usr/bin/env bash
# Install the Godot editor that CI uses, for running tests on Linux.
# Web export templates are left out: they are large, and CI does the export.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
version="$(sed -n 's/^  GODOT_VERSION: *//p' "$root/.github/workflows/pages.yml" | head -1)"
if [[ -z "$version" ]]; then
	echo "install_godot: no GODOT_VERSION in pages.yml" >&2
	exit 1
fi
bin="$HOME/.local/bin"
if [[ -x "$bin/godot" ]] && [[ "$("$bin/godot" --version 2>/dev/null)" == "$version".stable* ]]; then
	echo "Godot $version is already installed at $bin/godot"
	exit 0
fi
case "$(uname -s)-$(uname -m)" in
	Linux-x86_64) arch=x86_64 ;;
	Linux-aarch64 | Linux-arm64) arch=arm64 ;;
	*)
		echo "install_godot: Linux only; install Godot $version yourself" >&2
		exit 1
		;;
esac
name="Godot_v${version}-stable_linux.${arch}"
base="https://github.com/godotengine/godot-builds/releases/download/${version}-stable"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work"
curl --fail --silent --show-error --location --retry 3 --remote-name "$base/$name.zip"
curl --fail --silent --show-error --location --retry 3 --remote-name "$base/SHA512-SUMS.txt"
grep -F "  $name.zip" SHA512-SUMS.txt | sha512sum --check --strict
python3 -m zipfile -e "$name.zip" .
mkdir -p "$bin"
install -m 755 "$name" "$bin/godot"
"$bin/godot" --version
echo "Installed to $bin/godot. Add it to PATH: export PATH=\"$bin:\$PATH\""
