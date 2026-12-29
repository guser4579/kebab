"""Compare the four corners and one-point border in native Kebab captures.

Run with Pillow installed. Use synthetic feed fixtures and unscaled simulator
PNGs. The test recognizes the existing sheet colors in light and dark mode.
"""

import argparse
import json
import math
from pathlib import Path
from statistics import median

from PIL import Image


PALETTES = (
    ((244, 243, 240), (231, 229, 225)),
    ((17, 17, 18), (35, 35, 36)),
)


def measure(path, scale):
    image = Image.open(path).convert("RGB")
    width, height = image.size
    pixel = image.load()
    # The system draws its home indicator over the center of the resting
    # sheet on some simulator handoffs. Sample the flat edge on either side.
    middle = [
        *range(width // 5, 7 * width // 25, 8),
        *range(18 * width // 25, 4 * width // 5, 8),
    ]
    for fill, stroke in PALETTES:
        palette = {fill, stroke}
        rows = [
            y for y in range(height // 8, height)
            if sum(pixel[x, y] in palette for x in middle) >= 0.85 * len(middle)
        ]
        if len(rows) >= 60 * scale:
            break
    else:
        raise ValueError("No sheet surface found")

    top, bottom = min(rows), max(rows)
    center_y = (top + bottom) // 2
    left = min(x for x in range(width) if pixel[x, center_y] in palette)
    right = max(x for x in range(width) if pixel[x, center_y] in palette)
    depth = min(72 * scale, (bottom - top) // 2)
    outer_profiles = []
    inner_profiles = []
    for edge, dy in ((top, 1), (bottom, -1)):
        for side, dx in ((left, 1), (right, -1)):
            strip = range(0, (right - left) // 2)
            outer = []
            inner = []
            for offset in range(4 * scale, depth):
                y = edge + offset * dy
                def sample(i):
                    return pixel[side + i * dx, y]

                # The dimmed feed can contain isolated pixels identical to
                # the border or fill color in dark mode. Find the solid panel
                # first, then trace its adjacent border back toward the edge.
                fill_start = next(i for i in strip if all(sample(i + j) == fill for j in range(6)))
                border = next(
                    (i for i in range(fill_start - 1, max(-1, fill_start - 8 * scale), -1)
                     if sample(i) == stroke),
                    fill_start,
                )
                while border > 0 and sample(border - 1) == stroke:
                    border -= 1
                outer.append(border)
                inner.append(fill_start)
            outer_profiles.append(outer)
            inner_profiles.append(inner)

    straight_borders = []
    for side, dx in ((left, 1), (right, -1)):
        straight_borders.append(next(i for i in range(24) if pixel[side + i * dx, center_y] != stroke))
    for edge, dy in ((top, 1), (bottom, -1)):
        normal = [next(i for i in range(24) if pixel[x, edge + i * dy] != stroke) for x in middle]
        straight_borders.append(median(normal))

    # Normalize the observed horizontal stroke span by the local contour slope.
    # Use medians to absorb antialiasing and the 2x/3x pixel grid.
    curved_borders = []
    for outer, inner in zip(outer_profiles, inner_profiles):
        widths = []
        for i in range(2, len(outer) - 2):
            if outer[i] <= 2:
                continue
            slope = (outer[i + 2] - outer[i - 2]) / 4
            widths.append((inner[i] - outer[i]) / math.hypot(1, slope))
        curved_borders.append(round(median(widths), 2))

    return {
        "file": path.name,
        "scale": scale,
        "bounds_px": [left, top, right, bottom],
        "side_gutters_px": [left, width - 1 - right],
        "corner_insets_px": [outer_profiles[0][(offset - 4) * scale] for offset in (4, 8, 16, 24, 36)],
        "max_outer_corner_difference_px": max(max(xs) - min(xs) for xs in zip(*outer_profiles)),
        "max_inner_corner_difference_px": max(max(xs) - min(xs) for xs in zip(*inner_profiles)),
        "straight_border_px": straight_borders,
        "median_curve_border_px": curved_borders,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--scale", required=True, type=int, choices=(2, 3))
    parser.add_argument("--report-only", action="store_true", help="Measure baseline captures without assertions")
    parser.add_argument("screenshots", nargs="+", type=Path)
    args = parser.parse_args()
    results = [measure(path, args.scale) for path in args.screenshots]
    print(json.dumps(results, indent=2))
    if not args.report_only:
        reference = results[0]["corner_insets_px"]
        for result in results:
            assert result["max_outer_corner_difference_px"] <= 2, result
            assert result["max_inner_corner_difference_px"] <= 2, result
            assert all(abs(value - args.scale) <= 1 for value in result["straight_border_px"]), result
            curves = result["median_curve_border_px"]
            assert max(curves) - min(curves) <= 0.8, result
            assert all(abs(value - args.scale) <= 1 for value in curves), result
            assert all(abs(x - y) <= 2 for x, y in zip(reference, result["corner_insets_px"])), result


if __name__ == "__main__":
    main()
