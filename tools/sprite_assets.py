"""Generate MockUI tiles, hazards, props and UI sprites and export pixel frames.

The catalog at art/cel-shift/catalog.json lists every asset. Each group shares
one palette of at most 96 opaque colors and writes <group>/manifest.json.
Source sheets and prompts live in the wiki's sources/ folder; pass it with
--sources or set MIDCREEK_SOURCES.
"""

import argparse
import json
import subprocess
from pathlib import Path

from PIL import Image

if __package__:
    from . import art_sources
else:
    import art_sources

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "art/cel-shift"
MAX_EDGE = 2048
GROUP_COLORS = 96
STYLE = (
    "TRUE PIXEL ART game sprite in the same Cel Shift style as image 1: dark stepped pixel "
    "contours, small square color clusters, shaded material ramps, cool data center palette. "
    "Never smooth illustration, vector art, 3D render or painted concept art. "
    "Use actual TRANSPARENT RGBA output around the object. No checkerboard, backdrop, "
    "ground shadow, scenery, text, labels, logos or watermark unless the prompt asks for text."
)


def load_catalog(art=ART):
    catalog = json.loads((art / "catalog.json").read_text())
    work = art / "work/catalog.json"
    if work.exists():
        catalog["assets"].extend(json.loads(work.read_text())["assets"])
    return catalog


def asset_entry(name, art=ART):
    for asset in load_catalog(art)["assets"]:
        if asset["name"] == name:
            return asset
    raise KeyError(f"Unknown asset: {name}")


def layout(cell, frames):
    """Return the MockUI source sheet grid for an asset.

    MockUI accepts edges up to 2048 pixels and aspect ratios up to 3:1. Wide cells get a
    taller slot so a single cell stays within 3:1. The largest scale wins, then fewer rows.
    """
    width, height = cell
    slot_height = -(-max(height, -(-width // 3)) // 4) * 4
    best = None
    for rows in range(1, frames + 1):
        cols = -(-frames // rows)
        for scale in range(MAX_EDGE // min(width, slot_height), 0, -1):
            w, h = cols * width * scale, rows * slot_height * scale
            if (
                w <= MAX_EDGE and h <= MAX_EDGE
                and (width * scale) % 16 == 0 and (slot_height * scale) % 16 == 0
                and max(w / h, h / w) <= 3.0
            ):
                if best is None or scale > best["scale"]:
                    best = {"width": w, "height": h, "scale": scale, "cols": cols, "rows": rows,
                            "slot_height": slot_height}
                break
    if best is None:
        raise ValueError(f"No valid source layout for cell {cell} with {frames} frames")
    return best


def source_cell(asset):
    return asset.get("source_cell", asset["cell"])


def source_layout(asset):
    return layout(source_cell(asset), asset["frames"])


def prompt_text(asset):
    grid = source_layout(asset)
    width, height = grid["width"], grid["height"]
    frames = asset["frames"]
    if frames > 1:
        arrangement = (
            f"EXACT GRID: {grid['cols']} columns by {grid['rows']} rows of equal cells, each "
            f"{width // grid['cols']}x{height // grid['rows']}, read left to right then top to "
            f"bottom. Exactly {frames} animation frames, one per cell, at the same scale and "
            "position. Every frame differs. Leave any extra cells empty. No drawn grid lines or numbers."
        )
    else:
        arrangement = f"One object centered in the {width}x{height} canvas, as large as fits."
    if asset.get("keep_object"):
        return (
            "Edit image 1, a pixel art game sprite. Keep the same object, its shape, framing, size, position, pixel art "
            "style, palette and outlines exactly as they are. Keep the transparent background. "
            f"{arrangement}\n\nChange only: {asset['prompt']}"
        )
    return (
        "Edit image 1: replace its entire content with a new isolated game sprite described below. "
        "Keep unchanged from image 1: the pixel art style, the color palette, the outline treatment "
        f"and the lighting direction.\n\n{STYLE}\n\n{arrangement}\n\nOBJECT: {asset['prompt']}"
    )


def reference_path(asset, sources):
    """A reference under generated/ is a source file; any other reference is in the repository."""
    name = asset.get("reference", "art/cel-shift/environment/layers/equipment.png")
    if "/generated/" in name:
        return sources / name.removeprefix(art_sources.ART_PREFIX)
    return ROOT / name


def render(name, art=ART, sources=None):
    sources = art_sources.sources_root(sources)
    asset = asset_entry(name, art)
    grid = source_layout(asset)
    width, height = grid["width"], grid["height"]
    reference = reference_path(asset, sources)
    prompt_dir = sources / asset["group"] / "prompts"
    prompt_dir.mkdir(parents=True, exist_ok=True)
    prompt = prompt_text(asset)
    (prompt_dir / f"{name}.mock.md").write_text(
        f"---\nname: {name}\nsize: {width}x{height}\nquality: high\n---\n\n{prompt}\n"
    )
    target = sources / asset["group"] / "generated" / f"{name}.png"
    target.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run([
        "mockui", "edit", str(reference), "-p", prompt,
        "--strict-prompt", "--model", "sunburst", "--quality", "high",
        "--background", "transparent", "--size", f"{width}x{height}",
        "-o", str(target),
    ], check=True)
    sidecar = target.with_suffix(".png.metadata.json")
    data = json.loads(sidecar.read_text())
    data.pop("account", None)
    for item in data.get("inputs", []):
        item["path"] = art_sources.repo_path(item["path"], sources)
    data["source_image"] = art_sources.repo_path(reference, sources)
    sidecar.write_text(json.dumps(data, indent=2) + "\n")


def normalize(name, art=ART, sources=None):
    sources = art_sources.sources_root(sources)
    asset = asset_entry(name, art)
    cell_w, cell_h = asset["cell"]
    frames = asset["frames"]
    source_w, source_h = source_cell(asset)
    grid = layout((source_w, source_h), frames)
    width, height, scale = grid["width"], grid["height"], grid["scale"]
    slot_h = grid["slot_height"] * scale
    pad = (grid["slot_height"] - source_h) * scale // 2
    source = sources / asset["group"] / "generated" / f"{name}.png"
    image = Image.open(source).convert("RGBA")
    if image.size != (width, height):
        raise ValueError(f"{source}: wrong size {image.size}, expected {(width, height)}")
    output = art / asset["group"] / "frames" / name
    crops = []
    for index in range(frames):
        x = (index % grid["cols"]) * source_w * scale
        y = (index // grid["cols"]) * slot_h
        crop = image.crop((x, y, x + source_w * scale, y + slot_h))
        if asset.get("fit", "canvas") == "canvas":
            crop = crop.crop((0, pad, source_w * scale, pad + source_h * scale))
        crops.append(crop)
    fit = asset.get("fit", "canvas")
    boxes = [crop.getchannel("A").point(lambda value: 255 if value >= 128 else 0).getbbox()
             for crop in crops]
    for index, box in enumerate(boxes):
        if box is None:
            raise ValueError(f"{source}: {name} frame {index} is blank")
    if fit != "canvas":
        union = (min(b[0] for b in boxes), min(b[1] for b in boxes),
                 max(b[2] for b in boxes), max(b[3] for b in boxes))
        crops = [crop.crop(union) for crop in crops]
    fitted = []
    for index, crop in enumerate(crops):
        frame = _fit(crop, (cell_w, cell_h), fit)
        alpha = frame.getchannel("A").point(lambda value: 255 if value >= 128 else 0)
        if alpha.getbbox() is None:
            raise ValueError(f"{source}: {name} frame {index} is blank after resizing")
        frame.putalpha(alpha)
        frame.paste((0, 0, 0, 0), mask=alpha.point(lambda value: 255 if value == 0 else 0))
        fitted.append(frame)
    output.mkdir(parents=True, exist_ok=True)
    for old in output.glob("*.png"):
        old.unlink()
    paths = []
    for frame in fitted:
        path = output / f"{len(paths):02d}.png"
        frame.save(path)
        paths.append(path.relative_to(art / asset["group"]).as_posix())
    return paths


def _fit(crop, cell, fit):
    if fit in ("canvas", "fill"):
        return crop.resize(cell, Image.Resampling.BOX)
    if fit not in ("top", "bottom", "center"):
        raise ValueError(f"Unknown fit mode: {fit}")
    factor = min(cell[0] / crop.width, cell[1] / crop.height)
    size = (max(1, round(crop.width * factor)), max(1, round(crop.height * factor)))
    scaled = crop.resize(size, Image.Resampling.BOX)
    x = (cell[0] - size[0]) // 2
    y = {"top": 0, "bottom": cell[1] - size[1], "center": (cell[1] - size[1]) // 2}[fit]
    frame = Image.new("RGBA", cell, (0, 0, 0, 0))
    frame.paste(scaled, (x, y))
    return frame


def group_frames(group, art=ART):
    return sorted((art / group / "frames").rglob("*.png"))


def group_colors(group, art=ART):
    colors = set()
    for path in group_frames(group, art):
        with Image.open(path) as frame:
            colors.update(pixel[:3] for pixel in frame.convert("RGBA").getdata() if pixel[3])
    return colors


def _build_palette(samples, colors):
    """Median cut for most slots, then the farthest remaining colors for the reserved slots."""
    if not 1 <= colors <= 256:
        raise ValueError(f"Palette size must be 1 to 256, got {colors}")
    reserved = min(max(1, colors // 8), colors - 1) if len(samples) > colors else 0
    base_count = min(colors - reserved, len(samples))
    source = Image.new("RGB", (len(samples), 1))
    source.putdata(samples)
    base = source.quantize(colors=base_count, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    entries = base.getpalette()[: 3 * base_count]
    chosen = [tuple(entries[i : i + 3]) for i in range(0, len(entries), 3)]
    nearest = [min(_distance(color, entry) for entry in chosen) for color in samples]
    for _ in range(reserved):
        index = max(range(len(samples)), key=nearest.__getitem__)
        if nearest[index] == 0:
            break
        pick = samples[index]
        chosen.append(pick)
        nearest = [min(value, _distance(color, pick)) for value, color in zip(nearest, samples)]
    palette = Image.new("P", (1, 1))
    flat = [channel for color in chosen for channel in color]
    palette.putpalette(flat + flat[:3] * (256 - len(chosen)))
    return palette


def _distance(first, second):
    return sum((a - b) ** 2 for a, b in zip(first, second))


def apply_group_palette(group, art=ART, colors=GROUP_COLORS):
    paths = group_frames(group, art)
    frames = [Image.open(path).convert("RGBA") for path in paths]
    # Weight every distinct color once, so small saturated accents keep a palette slot.
    samples = sorted({pixel[:3] for frame in frames for pixel in frame.getdata() if pixel[3]})
    if not samples:
        raise ValueError(f"{group}: no opaque pixels")
    palette = _build_palette(samples, colors)
    for path, frame in zip(paths, frames):
        alpha = frame.getchannel("A")
        result = frame.convert("RGB").quantize(palette=palette, dither=Image.Dither.NONE).convert("RGBA")
        result.putalpha(alpha)
        result.paste((0, 0, 0, 0), mask=alpha.point(lambda value: 255 if value == 0 else 0))
        result.save(path)
    entries = palette.getpalette()
    distinct = list(dict.fromkeys(tuple(entries[i : i + 3]) for i in range(0, len(entries), 3)))
    swatch = Image.new("RGB", (len(distinct), 1))
    swatch.putdata(distinct)
    swatch.save(art / group / "palette.png")


def write_manifest(group, art=ART):
    manifest = {"version": 1, "assets": {}}
    for asset in load_catalog(art)["assets"]:
        if asset["group"] != group:
            continue
        frames = [f"frames/{asset['name']}/{index:02d}.png" for index in range(asset["frames"])]
        for path in frames:
            if not (art / group / path).is_file():
                raise ValueError(f"{group}/{asset['name']}: missing frame {path}")
        manifest["assets"][asset["name"]] = {"cell": asset["cell"], "fps": asset["fps"], "frames": frames}
    (art / group / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    return manifest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("operation", choices=("render", "normalize", "palette", "manifest"))
    parser.add_argument("--name")
    parser.add_argument("--group")
    parser.add_argument("--sources", type=Path, help="folder with the art sources (the wiki's sources/ folder)")
    args = parser.parse_args()
    if args.operation in ("render", "normalize") and not args.name:
        parser.error("--name is required")
    if args.operation in ("palette", "manifest") and not args.group:
        parser.error("--group is required")
    if args.operation == "render":
        render(args.name, sources=args.sources)
    elif args.operation == "normalize":
        print(args.name, normalize(args.name, sources=args.sources))
    elif args.operation == "palette":
        apply_group_palette(args.group)
        print(args.group, "colors:", len(group_colors(args.group)))
    else:
        print(args.group, "assets:", len(write_manifest(args.group)["assets"]))


if __name__ == "__main__":
    main()
