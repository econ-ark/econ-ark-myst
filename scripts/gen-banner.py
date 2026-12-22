# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy", "svgelements"]
# ///
"""Build banner.svg and favicon.svg from the four curves of the official Econ-ARK logo.

The curves are filled ribbons that taper at both ends. A non-uniform scale would distort the width
of a ribbon with its slope. This script stretches the centerline of each ribbon and rebuilds the
ribbon around it, with its half width scaled uniformly.

From the repository root:

    uv run --no-project scripts/gen-banner.py scripts/curves-crop.svg brand/
    inkscape brand/favicon.svg --export-type=png --export-filename=brand/favicon.png

A file target writes the banner alone, or the favicon alone with a third argument `favicon`.
rsvg-convert renders the same pixels as inkscape and packs the png differently.

scripts/curves-crop.svg came from the official EPS:
    gs -dEPSCrop -sDEVICE=pdfwrite -o color.pdf Econ-Ark_Logo_1536x768px.eps
    inkscape color.pdf --export-type=svg --export-plain-svg --export-filename=color.svg
    (drop the wordmark, keep the four colored paths)
    inkscape curves.svg --export-type=svg --export-area-drawing --export-plain-svg \
        --export-filename=curves-crop.svg
"""

import logging
import os
import sys

import numpy as np
from svgelements import SVG, Path

logging.basicConfig(format="%(message)s", level=logging.INFO)
log = logging.getLogger(__name__)

# The banner frame and the box of its curves
WIDTH, HEIGHT = 1600, 445
X0, X1, Y0, Y1 = 30.0, 1570.0, 26.0, 418.0
# Pen width in banner units where the logo's own ribbon is at its widest
PEN = 9.0

# The fills in the EPS, converted from CMYK, and the sRGB of the design guidelines
BRAND = {
    "#f9a72b": "#fbaf3f",
    "#ed127c": "#ed2a7b",
    "#00adef": "#00adef",
    "#40b93c": "#38b449",
}
# Drawing order, from the lowest curve, since the higher ones cross over it
ORDER = ["#40b93c", "#00adef", "#ed127c", "#f9a72b"]


def sample(path, n):
    return np.array([[p.x, p.y] for p in (path.point(t / n) for t in range(n + 1))])


def profile(path, stations=240):
    """Centerline and perpendicular half width of a ribbon, at evenly spaced x positions."""
    pts = sample(path, 40000)
    lo, hi = pts[:, 0].min(), pts[:, 0].max()
    xs = np.linspace(lo, hi, stations)
    tol = (hi - lo) / stations
    mid, half = [], []
    for x in xs:
        band = pts[np.abs(pts[:, 0] - x) <= tol, 1]
        if not len(band):
            continue
        mid.append((x, (band.min() + band.max()) / 2))
        half.append((band.max() - band.min()) / 2)
    mid = np.array(mid)
    # The vertical span overstates the width on a steep stretch; project it onto the normal
    slope = np.gradient(mid[:, 1], mid[:, 0])
    return mid, np.array(half) * np.cos(np.arctan(slope))


def rdp(points, eps):
    """Ramer-Douglas-Peucker: drop points the eye cannot see, keep the kinks."""
    if len(points) < 3:
        return points
    a, b = points[0], points[-1]
    ab = b - a
    length = float(np.hypot(*ab))
    rel = points - a
    dist = (
        np.abs(ab[0] * rel[:, 1] - ab[1] * rel[:, 0]) / length
        if length
        else np.hypot(*rel.T)
    )
    far = int(np.argmax(dist))
    if dist[far] <= eps:
        return np.array([a, b])
    return np.vstack([rdp(points[: far + 1], eps)[:-1], rdp(points[far:], eps)])


def ribbon(mid, half, eps=0.25):
    """Offset a centerline by a half width on both sides and close the loop."""
    tangent = np.gradient(mid, axis=0)
    tangent /= np.hypot(tangent[:, 0], tangent[:, 1])[:, None]
    normal = np.column_stack([-tangent[:, 1], tangent[:, 0]])
    upper = rdp(mid + normal * half[:, None], eps)
    lower = rdp(mid - normal * half[:, None], eps)
    loop = np.vstack([upper, lower[::-1]])
    return path_data(loop) + " Z", len(loop)


def path_data(points):
    """An SVG path through the points, to a tenth of a unit."""
    return "M " + " L ".join("%.1f %.1f" % (x, y) for x, y in points)


def fit(shapes, x0, y0, x1, y1):
    """Stretch the centerlines onto the box (x0, y0) to (x1, y1). Also returns both scales."""
    every = np.vstack([mid for mid, _ in shapes.values()])
    gx0, gx1 = every[:, 0].min(), every[:, 0].max()
    gy0, gy1 = every[:, 1].min(), every[:, 1].max()
    sx, sy = (x1 - x0) / (gx1 - gx0), (y1 - y0) / (gy1 - gy0)
    mids = {
        color: np.column_stack(
            [x0 + (mid[:, 0] - gx0) * sx, y0 + (mid[:, 1] - gy0) * sy]
        )
        for color, (mid, _) in shapes.items()
    }
    return mids, sx, sy


def write(target, svg):
    with open(target, "w") as handle:
        handle.write(svg)
    log.info("wrote %s, %d bytes", target, len(svg))


def read(source):
    curves = {
        str(e.fill).lower(): e
        for e in SVG.parse(source).elements()
        if isinstance(e, Path)
    }
    missing = set(ORDER) - set(curves)
    if missing:
        raise SystemExit(f"{source} is missing the curves for {sorted(missing)}")
    return {color: profile(curves[color]) for color in ORDER}


def favicon(shapes, target, size=256, margin=26, pen=13):
    """A square tile of the curves, with lines wide enough to tell apart at 16 pixels."""
    mids, _, _ = fit(shapes, margin, margin, size - margin, size - margin)
    drawn = [
        f'    <path d="{path_data(rdp(mids[color], 0.4))}" stroke="{BRAND[color]}"/>'
        for color in ORDER
    ]

    svg = (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {size} {size}"'
        f' width="{size}" height="{size}" role="img"'
        f' aria-label="The four Econ-ARK logo curves on a deep blue tile">\n'
        f'  <rect width="{size}" height="{size}" fill="#1f476b"/>\n'
        f'  <g fill="none" stroke-width="{pen}" stroke-linecap="round"'
        f' stroke-linejoin="round">\n' + "\n".join(drawn) + "\n  </g>\n</svg>\n"
    )
    write(target, svg)


def banner(shapes, target):
    mids, sx, sy = fit(shapes, X0, Y0, X1, Y1)
    widest = max(half.max() for _, half in shapes.values())
    pen = PEN / 2 / widest
    log.info(
        "scale x %.4f, y %.4f (squashed %.2f to 1); pen %.4f", sx, sy, sx / sy, pen
    )

    drawn = []
    for color in ORDER:
        _, half = shapes[color]
        d, n = ribbon(mids[color], half * pen)
        log.info("%s: %d stations as a %d point ribbon", color, len(half), n)
        drawn.append(f'      <path d="{d}" fill="{BRAND[color]}"/>')

    note = (
        "  <!--\n"
        "    The default banner for an Econ-ARK paper: the four curves of the official logo,\n"
        "    stretched to the width of a banner. Each path is the centreline of one curve in\n"
        "    Econ-Ark_Logo_1536x768px.eps, rebuilt at banner proportions with the logo's own\n"
        "    taper and a pen that stays even across the stretch. Drawing them this way keeps\n"
        "    what the logo says: the curves leave one origin, each kinks where it stops being\n"
        "    bound by the constraint, and the kinks sit on one line.\n"
        "\n"
        "    preserveAspectRatio is none, so the fan reaches the corners of whatever box holds\n"
        "    it. The curves all leave one point at the lower left and open out to the right\n"
        "    edge, so under a non-uniform scale that reading survives and only the steepness\n"
        "    changes. Why a caller would want that belongs to the caller.\n"
        "  -->\n"
    )
    svg = (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {WIDTH} {HEIGHT}"'
        f' width="{WIDTH}" height="{HEIGHT}" preserveAspectRatio="none" role="img"'
        f' aria-label="The four Econ-ARK logo curves, stretched across a deep blue field">\n'
        + note
        + f'  <rect width="{WIDTH}" height="{HEIGHT}" fill="#1f476b"/>\n'
        f"  <g>\n" + "\n".join(drawn) + "\n  </g>\n</svg>\n"
    )
    write(target, svg)


if __name__ == "__main__":
    shapes = read(sys.argv[1])
    target = sys.argv[2]
    if len(sys.argv) > 3 and sys.argv[3] == "favicon":
        favicon(shapes, target)
    elif os.path.isdir(target):
        banner(shapes, os.path.join(target, "banner.svg"))
        favicon(shapes, os.path.join(target, "favicon.svg"))
    else:
        banner(shapes, target)
