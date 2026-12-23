#!/usr/bin/env bash
# Install the Godot editor that CI uses, for running tests on Linux.
# Add --web for the web export templates, which browser captures need.
set -euo pipefail
web=false
case "${1:-}" in
	"") ;;
	--web) web=true ;;
	*)
		echo "usage: tools/install_godot.sh [--web]" >&2
		exit 1
		;;
esac
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
version="$(sed -n 's/^  GODOT_VERSION: *//p' "$root/.github/workflows/pages.yml" | head -1)"
if [[ -z "$version" ]]; then
	echo "install_godot: no GODOT_VERSION in pages.yml" >&2
	exit 1
fi
bin="$HOME/.local/bin"
templates="$HOME/.local/share/godot/export_templates/${version}.stable"
have_web() { [[ -s "$templates/web_nothreads_release.zip" && -s "$templates/web_nothreads_debug.zip" ]]; }
if { ! $web || have_web; } && [[ -x "$bin/godot" ]] && [[ "$("$bin/godot" --version 2>/dev/null)" == "$version".stable* ]]; then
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
fetch() {
	curl --fail --silent --show-error --location --retry 3 --remote-name "$base/$1"
	grep -F "  $1" SHA512-SUMS.txt | sha512sum --check --strict
}
curl --fail --silent --show-error --location --retry 3 --remote-name "$base/SHA512-SUMS.txt"
fetch "$name.zip"
python3 -m zipfile -e "$name.zip" .
mkdir -p "$bin"
install -m 755 "$name" "$bin/godot"
if $web && ! have_web; then
	pack="Godot_v${version}-stable_export_templates.tpz"
	fetch "$pack"
	mkdir -p "$templates"
	python3 - "$pack" "$templates" <<'PY'
import pathlib, sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as pack:
    for name in ("web_nothreads_release.zip", "web_nothreads_debug.zip", "version.txt"):
        pathlib.Path(sys.argv[2], name).write_bytes(pack.read(f"templates/{name}"))
PY
	echo "Installed web export templates to $templates"
fi
"$bin/godot" --version
echo "Installed to $bin/godot. Add it to PATH: export PATH=\"$bin:\$PATH\""
