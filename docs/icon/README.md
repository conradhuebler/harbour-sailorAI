# App icon

**Picture:** at night, a small friendly robot (rounded head, antenna, two dark dot eyes
and a soft smile) sits at the stern of a sailing boat. Above the horizon is an "LLM star
sky": warm stars of different sizes joined by faint links, like attention between tokens.
The sea is a subtle neural-network lattice in perspective, larger near the viewer and
fainter toward the horizon, with a gentle sine swell. The stars are mirrored in it as dim,
vertically smeared points that fade with distance. A soft glow lies under the hull.
(Claude Generated)

**Family:** follows the qml-tidalplayer / harbour-tidalplayer and ALIMA icons: same dark
rounded tile (`rect 4,4 120x120 rx 27`, gradient `#1e1b1f` → `#0a090b`), diagonal white
sheen (10 % → 0), 1.5 px rim `#ff7a5f` at 16 %, subject in the red gradient
`#ffa771` → `#f8503f` → `#d4183f`. Warm light only for accents: stars `#ffe6d6`, star
reflections `#ffd2b8`, deck/torso `#ff7a5f`, face `#5a1f24`, outlines `#141114`.

**Files:** `harbour-sailorAI.svg` (the icon, static, viewBox 0 0 128 128),
`gen_icon.py` (writes the SVG; computes the sea lattice, stars, links and reflections),
`compare.png` (current icon and the previous version at 172/128/86 px beside the
sibling icons, on dark and light backgrounds).

**Re-render** (from the repo root, needs only `rsvg-convert`):

    python3 docs/icon/gen_icon.py      # only if you change the generator
    scripts/render-icon.sh             # icons/{86,108,128,172}/ + sailorAI.png (911 px)
