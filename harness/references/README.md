# Reference pack (P1)

Local tuning references for the Milky Way v2 shader. Not redistributed; attribution
and licenses recorded here (also for the P13 Shadertoy header note).

## Galactic-projection panoramas (map-mode ground truth)

| File | What / role | Projection | Source / license |
|---|---|---|---|
| `eso-brunier-panorama.jpg` | **Main structure + color ground truth.** 6000×3000. | Equirect galactic, center (0,0), ℓ increases LEFTWARD (numerically validated — see atlas) | ESO/S. Brunier ([eso0932a](https://www.eso.org/public/images/eso0932a/)), CC BY 4.0 |
| `eso-brunier-grid.jpg` | Generated 15° graticule burned onto the above (ℓ=0 / b=0 in red). For P3 atlas tracing. | same | derived locally |
| `eso-brunier-blur1p5deg.jpg` | Generated 1.5°-Gaussian-blurred copy, 3000×1500. **Designated comparison target for all diffuse-only gates (P4–P8)** per protocol rule 3. | same | derived locally |
| `gaia-edr3-galactic-4k.png` | Photometrically clean secondary (star-density truth; less artistic processing). 4000×2000. | same (mapping exact by construction) | ESA/Gaia/DPAC ([EDR3 equirect](https://sci.esa.int/web/gaia/-/the-colour-of-the-sky-from-gaia-s-early-data-release-3-equirectangular-projection)), CC BY-SA 3.0 IGO, acknowledgement: A. Moitinho |

## Shape priors (pre-extinction skeleton layer only — never brightness targets)

| File | What / role | Notes | Source / license |
|---|---|---|---|
| `cobe-dirbe-bulge-nir.png` | Near-IR (1.25/2.2/3.5 µm) galactic center closeup, 60°×20°. **Direct observation of the pre-extinction skeleton**: true ridge thinness + bulge shape. Motivated the sech² scale-height sharpening (P5c). | LOG intensity scale — contour shapes valid, apparent glow extent inflated; never use for amplitudes. Mollweide over this small span ≈ negligible distortion. | NASA COBE/DIRBE ([LAMBDA](https://lambda.gsfc.nasa.gov/product/cobe/dirbe_image.html)), public domain |
| `cobe-dirbe-allsky-nir.jpg` | Near-IR false-color all-sky (Aitoff). Whole-disk shape context. | Aitoff projection — do NOT overlay against equirect maps; qualitative reference only. | same |
| `allsky-2mass.jpg` | **Primary P4 glow shape reference (added 2026-07-10).** 2MASS near-IR all-sky mosaic, 9600×4800 equirect galactic — same projection as map mode, so overlay / difference / light-profile tools are all geometrically valid against it. Much finer core detail than DIRBE. | Display stretch unknown (log-ish) — shape/contour prior only, never amplitudes. Composed of resolved stars: strip-average when profiling. Dark-lane silhouettes visible near the plane are dust (NOT part of the P4 glow model). | 2MASS/IPAC-Caltech & UMass ([2MASS gallery](https://www.ipac.caltech.edu/2mass/gallery/showcase/allsky/index.html)), publicly released image |
| `Milky_Way_infrared.jpg` | Same 2MASS mosaic in Aitoff ellipse (user-added 2026-07-10). | Aitoff — qualitative only, do not overlay/profile. Prefer `allsky-2mass.jpg`. | same survey; via Wikimedia |

## Perspective references

| File | What / role | Projection & exposure notes | Source / license |
|---|---|---|---|
| `core-sagittarius-alpsdake.jpg` | Core region over a mountain horizon. **Doubles as the enhanced-naked-eye reference** (single 10 s untracked exposure). | Rectilinear 18 mm on APS-C (≈29 mm FF-equiv): ~64°×46° FOV. f/3.5, ISO 12800, Canon Kiss X7i. Geometry gates: map mode only (protocol rule 2). | Alpsdake, [Wikimedia](https://commons.wikimedia.org/wiki/File:Milky_Way_and_Sagittarius.JPG), CC BY-SA 4.0 |
| `cygnus-deneb-sadr-donatiello.jpg` | Deneb–Sadr / Cygnus star cloud close-up. Structure identification in Cygnus. | Deep tracked/stacked mosaic, strong H-α — **far deeper than naked eye; never a brightness-gate target.** FOV ~15–20° (Deneb–Sadr ≈ 8.4° spans mid-frame). | Giuseppe Donatiello, [Wikimedia](https://commons.wikimedia.org/wiki/File:Region_between_the_stars_Deneb_and_Sadr.jpg), CC0 |
| `summer-triangle-donatiello.jpg` | Wide Summer-Triangle framing (Vega–Deneb–Altair): the P6 "band splits into two rails" gate view. | Wide-angle, exact lens unknown — treat FOV as approximate; composition/brightness judgments only. | Giuseppe Donatiello, [Wikimedia](https://commons.wikimedia.org/wiki/File:Summer_Triangle2.jpg), CC0 |
| `milkyway-zenith-annotated-eso.jpg` | **Labeled** all-sky image (annotations) — landmark identification aid. | All-sky/fisheye projection — labels only, never geometry. | Kouij Ohnishi / IAU OAE ([ann22042s](https://commons.wikimedia.org/wiki/File:The_Milky_Way_Across_the_Zenith_(ann22042s).jpg)), CC BY 4.0 |

## Rules of use (from the plan's tuning protocol)

1. Geometry disputes → map mode vs the gridded/blurred panorama only.
2. Diffuse-only gates (P4–P8) → compare against `eso-brunier-blur1p5deg.jpg`.
3. From P9 (stars exist) → raw `eso-brunier-panorama.jpg`.
4. Brightness anchors are display-space ratios (see `V2 Landmark Atlas.md`).
