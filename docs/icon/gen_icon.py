#!/usr/bin/env python3
# Claude Generated
# Generates docs/icon/harbour-sailorAI.svg: computes the perspective node
# lattice (the "neural sea") and writes a static, self-contained SVG.
# Usage (from the repo root): python3 docs/icon/gen_icon.py [out.svg]
# then scripts/render-icon.sh to rebuild the PNGs.
import math
import sys

HORIZON = 70.0      # screen y of the horizon
CX = 64.0           # vanishing point x
FX = 30.0           # horizontal focal length
FY = 34.0           # vertical focal length x camera height

# world columns (X) and depth rows (Z), nearest row first
DX = 1.0
COLS = [i * DX for i in range(-6, 7)]
ROWS = [0.74, 1.05, 1.6, 2.6, 4.5]
MAX_ABS_X = 5.0
WAVE_A = 0.16       # wave amplitude (fraction of camera height)
WAVE_K = 1.7        # wave number along X
WAVE_D = 2.3        # phase shift per unit depth


def project(X, Z):
    h = 1.0 + WAVE_A * math.sin(WAVE_K * X + WAVE_D * Z + 0.6)
    return CX + FX * X / Z, HORIZON + FY * h / Z


def visible(p, margin=6):
    return -margin <= p[0] <= 128 + margin and p[1] <= 128 + margin


def fmt(v):
    s = "%.2f" % v
    return s.rstrip("0").rstrip(".") if "." in s else s


def lattice():
    nodes = {}
    for zi, Z in enumerate(ROWS):
        for xi, X in enumerate(COLS):
            if abs(X) <= MAX_ABS_X:
                nodes[(zi, xi)] = project(X, Z)
    lines = []
    for zi, Z in enumerate(ROWS):
        op = [0.5, 0.42, 0.33, 0.24, 0.16][zi]
        w = [1.3, 1.1, 0.95, 0.85, 0.8][zi]
        for xi in range(len(COLS)):
            a = nodes.get((zi, xi))
            if a is None:
                continue
            nb = nodes.get((zi, xi + 1))           # along the wave crest
            if nb and (visible(a) or visible(nb)):
                lines.append((a, nb, w, op))
            nd = nodes.get((zi + 1, xi))           # into the depth
            if nd and (visible(a) or visible(nd)):
                lines.append((a, nd, max(0.8, w * 0.8), op * 0.75))
            if (xi + zi) % 3 == 0:                 # sparse diagonals: a net, not a grid
                ng = nodes.get((zi + 1, xi + 1 if X_SIGN(xi) else xi - 1))
                if ng and (visible(a) or visible(ng)):
                    lines.append((a, ng, max(0.8, w * 0.7), op * 0.55))
    circles = []
    for (zi, xi), p in nodes.items():
        if visible(p, 3):
            r = max(0.9, 2.3 / ROWS[zi])
            circles.append((p[0], p[1], r, [0.6, 0.5, 0.4, 0.3, 0.22][zi]))
    return lines, circles


def X_SIGN(xi):
    # diagonals lean outward, as perspective lines do
    return COLS[xi] >= 0


# LLM star sky: (x, y, radius, brightness 0..1); hand-placed in the free sky
# left of the mainsail and right of the jib. Stars behind the sails are hidden.
STARS = [
    (14, 34, 1.1, 0.55), (22, 20, 1.6, 0.95), (35, 27, 1.0, 0.5),
    (45, 13, 1.3, 0.75), (30, 40, 0.9, 0.45), (52, 30, 0.9, 0.45),
    (82, 13, 1.2, 0.7), (97, 21, 1.8, 1.0), (112, 30, 1.0, 0.55),
    (106, 46, 1.3, 0.75), (117, 55, 0.9, 0.45), (90, 36, 0.9, 0.45),
]
# faint "attention" links between star indices
LINKS = [(0, 1), (1, 2), (1, 3), (2, 4), (2, 5), (3, 5),
         (6, 7), (7, 8), (7, 11), (8, 9), (9, 10), (11, 9)]
REFL_K = 0.72       # reflections: compressed mirror about the horizon


def sky():
    out = []
    for i, j in LINKS:
        a, b = STARS[i], STARS[j]
        out.append('      <line x1="%s" y1="%s" x2="%s" y2="%s"/>'
                   % (fmt(a[0]), fmt(a[1]), fmt(b[0]), fmt(b[1])))
    links = "\n".join(out)
    halos, cores, refl = [], [], []
    for (x, y, r, b) in STARS:
        if b >= 0.7:   # soft halo only on the brighter stars
            halos.append('      <circle cx="%s" cy="%s" r="%s" fill-opacity="%s"/>'
                         % (fmt(x), fmt(y), fmt(r * 2.6), fmt(0.35 * b)))
        cores.append('      <circle cx="%s" cy="%s" r="%s" fill-opacity="%s"/>'
                     % (fmt(x), fmt(y), fmt(r), fmt(b)))
        d = HORIZON - y
        ry = HORIZON + REFL_K * d
        fade = max(0.0, 1.0 - d / 110.0)
        refl.append('      <ellipse cx="%s" cy="%s" rx="%s" ry="%s" fill-opacity="%s"/>'
                    % (fmt(x), fmt(ry), fmt(r * 0.8), fmt(r * 2.2), fmt(0.85 * b * fade)))
    return links, "\n".join(halos), "\n".join(cores), "\n".join(refl)


def svg():
    lines, circles = lattice()
    L = ['        <line x1="%s" y1="%s" x2="%s" y2="%s" stroke-width="%s" stroke-opacity="%s"/>'
         % (fmt(a[0]), fmt(a[1]), fmt(b[0]), fmt(b[1]), fmt(w), fmt(op))
         for (a, b, w, op) in lines]
    C = ['        <circle cx="%s" cy="%s" r="%s" fill-opacity="%s"/>'
         % (fmt(x), fmt(y), fmt(r), fmt(op)) for (x, y, r, op) in circles]
    links, halos, cores, refl = sky()
    return (TEMPLATE.replace("@HORIZON@", fmt(HORIZON))
            .replace("@SKYLINKS@", links).replace("@HALOS@", halos)
            .replace("@STARS@", cores).replace("@STARREFL@", refl)
            .replace("@LINES@", "\n".join(L)).replace("@NODES@", "\n".join(C)))


TEMPLATE = r'''<?xml version="1.0" encoding="UTF-8"?>
<!-- Claude Generated — app icon: a small friendly robot sails a boat at night
     across a sea drawn as a subtle perspective neural-network lattice, under
     a sky of stars linked like a small network, mirrored softly in the water
     (SailorAI). Same tile, sheen, rim and palette as the qml-tidalplayer icon. -->
<svg width="128" height="128" viewBox="0 0 128 128" xmlns="http://www.w3.org/2000/svg">
  <defs>
    <linearGradient id="tile" x1="0" y1="0" x2="0.35" y2="1">
      <stop offset="0" stop-color="#1e1b1f"/>
      <stop offset="1" stop-color="#0a090b"/>
    </linearGradient>
    <linearGradient id="sheen" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#ffffff" stop-opacity="0.10"/>
      <stop offset="0.45" stop-color="#ffffff" stop-opacity="0"/>
    </linearGradient>
    <!-- the family gradient (tidalplayer bars) -->
    <linearGradient id="red" gradientUnits="userSpaceOnUse"
                    x1="34" y1="14" x2="96" y2="96">
      <stop offset="0" stop-color="#ffa771"/>
      <stop offset="0.55" stop-color="#f8503f"/>
      <stop offset="1" stop-color="#d4183f"/>
    </linearGradient>
    <linearGradient id="hullGrad" gradientUnits="userSpaceOnUse"
                    x1="0" y1="82" x2="0" y2="97">
      <stop offset="0" stop-color="#f8503f"/>
      <stop offset="1" stop-color="#d4183f"/>
    </linearGradient>
    <!-- sea: deep red at the horizon, bright near the viewer -->
    <linearGradient id="sea" gradientUnits="userSpaceOnUse"
                    x1="0" y1="72" x2="0" y2="124">
      <stop offset="0" stop-color="#d4183f"/>
      <stop offset="0.45" stop-color="#f8503f"/>
      <stop offset="1" stop-color="#ffa771"/>
    </linearGradient>
    <!-- faint glow along the horizon -->
    <radialGradient id="horizonGlow" cx="64" cy="@HORIZON@" r="60"
                    gradientUnits="userSpaceOnUse"
                    gradientTransform="translate(0,@HORIZON@) scale(1,0.2) translate(0,-@HORIZON@)">
      <stop offset="0" stop-color="#f8503f" stop-opacity="0.5"/>
      <stop offset="1" stop-color="#f8503f" stop-opacity="0"/>
    </radialGradient>
    <!-- reflection fades out with distance from the water line
         (pre-transform space, so it is mirrored with the shapes) -->
    <linearGradient id="mirror" gradientUnits="userSpaceOnUse"
                    x1="0" y1="80" x2="0" y2="14">
      <stop offset="0" stop-color="#f8503f" stop-opacity="0.6"/>
      <stop offset="1" stop-color="#ffa771" stop-opacity="0"/>
    </linearGradient>
    <filter id="soften" x="-25%" y="-25%" width="150%" height="150%">
      <feGaussianBlur stdDeviation="1.6"/>
    </filter>
    <filter id="halo" x="-100%" y="-100%" width="300%" height="300%">
      <feGaussianBlur stdDeviation="1.2"/>
    </filter>
    <filter id="smear" x="-100%" y="-50%" width="300%" height="200%">
      <feGaussianBlur stdDeviation="0.5 0.9"/>
    </filter>
    <filter id="glow" x="-50%" y="-100%" width="200%" height="300%">
      <feGaussianBlur stdDeviation="3"/>
    </filter>
    <clipPath id="tileClip">
      <rect x="4" y="4" width="120" height="120" rx="27"/>
    </clipPath>

    <!-- ship parts, reused for the reflection; bow to the right, seen
         three-quarter from above so the deck shows -->
    <path id="mainsail" d="M64 14 L64 75 L36 75 Q52 46 64 14 Z"/>
    <path id="jib" d="M69 22 Q87 48 100 77 L69 76 Z"/>
    <path id="hullSide" d="M28 83 Q68 90 108 81 Q96 95 66 96 Q42 96 33 92 Z"/>
  </defs>

  <rect x="4" y="4" width="120" height="120" rx="27" fill="url(#tile)"/>
  <rect x="4" y="4" width="120" height="120" rx="27" fill="url(#sheen)"/>

  <g clip-path="url(#tileClip)">
    <!-- horizon glow and line -->
    <rect x="4" y="50" width="120" height="40" fill="url(#horizonGlow)"/>
    <line x1="4" y1="@HORIZON@" x2="124" y2="@HORIZON@" stroke="#f8503f"
          stroke-opacity="0.4" stroke-width="0.9"/>

    <!-- LLM star sky: stars as tokens, faint links as attention -->
    <g id="sky">
      <g stroke="#ffa771" stroke-opacity="0.28" stroke-width="0.8" stroke-linecap="round">
@SKYLINKS@
      </g>
      <g fill="#ffa771" filter="url(#halo)">
@HALOS@
      </g>
      <g fill="#ffe6d6">
@STARS@
      </g>
    </g>

    <!-- star reflections: dim, smeared vertically, fading with distance -->
    <g id="starReflections" fill="#ffd2b8" filter="url(#smear)">
@STARREFL@
    </g>

    <!-- water: neural-network lattice in perspective, receding to the horizon -->
    <g id="water">
      <g stroke="url(#sea)" stroke-linecap="round">
@LINES@
      </g>
      <g fill="url(#sea)">
@NODES@
      </g>
    </g>

    <!-- the hull lights up the network beneath it -->
    <ellipse cx="68" cy="97" rx="40" ry="5" fill="#f8503f" fill-opacity="0.45"
             filter="url(#glow)"/>

    <!-- reflection: mirrored about the water line, squashed, blurred -->
    <g transform="translate(0,128.25) scale(1,-0.35)" filter="url(#soften)"
       fill="url(#mirror)">
      <use href="#mainsail"/>
      <use href="#jib"/>
    </g>
  </g>

  <!-- ship -->
  <g id="ship">
    <use href="#mainsail" fill="url(#red)"/>
    <use href="#jib" fill="url(#red)"/>
    <!-- mast -->
    <rect x="65" y="11" width="3" height="71" rx="1.5" fill="#ffa771"/>
    <!-- deck (seen from above) -->
    <path d="M26 78 Q70 73 108 81 Q68 90 28 83 Z" fill="#ff7a5f"/>
  </g>

  <!-- robot at the stern, sitting in the boat: the hull hides its lower
       body; a dark outline keeps it apart from the sail. Calm face: two
       small dark eyes and a soft smile, no visor, no glow. -->
  <g id="robot" stroke="#141114" stroke-width="1.4" stroke-linejoin="round">
    <!-- antenna -->
    <line x1="38" y1="50" x2="38" y2="45.5" stroke="#ffa771" stroke-width="1.8"
          stroke-linecap="round"/>
    <circle cx="38" cy="44" r="2.1" fill="#ffa771"/>
    <!-- torso, its lower part hidden by the hull -->
    <rect x="30" y="67" width="16" height="25" rx="6" fill="#ff7a5f"/>
    <!-- soft, rounded head -->
    <rect x="26.5" y="49.5" width="23" height="18" rx="7" fill="#ffa771"/>
    <g stroke="none" fill="#5a1f24">
      <circle cx="33.4" cy="57" r="1.6"/>
      <circle cx="42.6" cy="57" r="1.6"/>
    </g>
    <path d="M35.4 61.4 Q38 63.2 40.6 61.4" fill="none" stroke="#5a1f24"
          stroke-width="1.2" stroke-linecap="round"/>
  </g>

  <!-- near side of the hull, in front of the robot -->
  <use href="#hullSide" fill="url(#hullGrad)"/>

  <rect x="4.75" y="4.75" width="118.5" height="118.5" rx="26.25"
        fill="none" stroke="#ff7a5f" stroke-opacity="0.16" stroke-width="1.5"/>
</svg>
'''

if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "docs/icon/harbour-sailorAI.svg"
    with open(out, "w") as fh:
        fh.write(svg())
    print("wrote", out)
