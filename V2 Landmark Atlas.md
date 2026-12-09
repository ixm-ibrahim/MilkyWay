# V2 Landmark Atlas

Status: **TRACED (P3 complete, 2026-07-09).**
Method: numeric moment-fits on the 1.5°-blurred panorama (brightness/darkness-weighted
centroid + second moments → position, 2σ extents, position angle), longitude profile
and rift darkness-ridge extracted per-column, all visually confirmed on the gridded
overlay: `harness/captures/p3-traced-overlay.jpg`. Anchors re-measured on the raw
panorama at traced positions.

## Projection convention (validated in P1/P2)

Equirect galactic, center (0,0), **ℓ increasing LEFTWARD**, b up:
`x = W(0.5 − wrap180(ℓ)/360)`, `y = H(0.5 − b/180)`.
Validated numerically (LMC/SMC luma test) and by the P2 map-mode graticule overlay.

**Panorama alignment note:** the three off-band objects fit ~2–3° from catalog
positions (LMC obs (277.7,−31.6) vs cat (280.5,−32.9); SMC obs (300.7,−42.8) vs cat
(302.8,−44.3); M31 obs (118.7,−22.6) vs cat (121.2,−21.6)) — the photographic
panorama's frame is slightly offset from true galactic away from the plane. Per the
project fidelity standard, **the panorama wins**; catalog values noted for a future
real-orientation upgrade.

## F20 calibration anchors — FINAL (display space, raw panorama, traced positions)

| Anchor | (ℓ, b) | box | display luma | ratio |
|---|---|---|---|---|
| **Large Sgr star cloud (THE anchor)** | (3.2, −3.1) | 2.5° | 170.7 | **1.00** |
| Norma cloud | (328.5, −1.2) | 2.5° | 141.9 | 0.83 |
| Scutum cloud | (23.9, −2.3) | 2.5° | 102.7 | 0.60 |
| Cygnus cloud | (68.1, +3.2) | 3° | 67.4 | 0.39 |
| Anticenter band (avg ℓ 165/180/195) | — | 4° | 53.4 | 0.31 |
| Sky floor (avg 4 points, b = ±40) | — | 5° | 11.7 | 0.069 |

Exposure matching (protocol rule 8): adjust LOOK_EXPOSURE until the rendered Large
Sgr crop means 170.7/255; then judge the gate.

## Ownership split (decided at P3, revisited only at P9's total gate)

**Buffer C (diffuse glow) owns 70% of the blurred band's display brightness;
Buffer B (unresolved + resolved starlight) supplies the remaining ~30% as grain.**
Rationale: at 1.5° blur the band is dominated by smooth unresolved glow; the sparkle
and granularity photos show at native resolution is star-side. All P4–P8 gates judge
Buffer C against 0.70 × the blurred-reference values above.

## Landmarks — TRACED (moment fits, blurred map; extents are 2σ in degrees)

| Feature | ℓ | b | semi-axes (deg) | PA° ① | peak / bg luma ② | Status |
|---|---|---|---|---|---|---|
| Large Sagittarius cloud | 3.2 | −3.1 | 3.4 × 2.7 | −6 | 173 / 112 | TRACED |
| M24 (small Sgr cloud) | 13.0 | −1.5 | 2.0 × 1.8 | −31 | 105 / 81 | TRACED |
| Scutum cloud | 23.9 | −2.3 | 2.8 × 2.0 | −81 | 93 / 51 | TRACED |
| Aquila patches | 40.3 | −3.3 | 7.4 × 2.5 | −1 | 71 / 40 | TRACED |
| Cygnus cloud | 68.1 | +3.2 | 7.1 × 3.4 | −2 | 71 / 46 | TRACED |
| Carina cloud | 286.0 | +0.3 | 4.3 × 2.4 | +23 | 110 / 74 | TRACED |
| Centaurus stretch | 314.3 | −0.7 | 8.6 × 2.8 | −14 | 99 / 77 | TRACED |
| Norma cloud | 328.5 | −1.2 | 4.2 × 2.4 | −20 | 124 / 88 | TRACED |
| Scorpius/Ara patch | 345.7 | −2.3 | 5.5 × 2.5 | +1 | 122 / 78 | TRACED |
| Coalsack (dark) | 302.2 | −1.8 | 5.4 × 3.7 | −45 | dark: 107→79 | TRACED |
| LMC | 277.7 | −31.6 | 4.0 × 3.8 | +74 | 61 / 14 | TRACED ③ |
| SMC | 300.7 | −42.8 | 2.2 × 1.9 | +16 | 33 / 12 | TRACED ③ |
| M31 | 117.8 | −23.3 | 1.7 × 0.8 ⑤ | +42 | 24 / 16 | TRACED ③ (position: raw-map refit + user eye-trace, converged within 0.15°; PA +42 = user's screen-CCW-50° correction converted to atlas convention) |
| Bulge glow | see ④ | | ~11.7 × 5.7 obs | −2 | 173 / 83 | TRACED ④ |

① PA measured CCW from +ℓ toward +b, in the (ℓ, b) plane.
② peak/bg from the blurred map: `peak − bg` is the landmark's additive contribution
above the local band — the P5 authoring weight. Peak is the gate target level.
③ Off-band: exist only as explicit landmarks (skeleton never reaches them).
⑤ M31 extent/PA are low-confidence (faintest fit in the set, 8 luma units of
contrast); position is solid (peak-search + refit on raw map). It's an optional
accent — refine at P5 authoring if it reads wrong.
④ Bulge glow is AUTHORED pre-extinction, symmetric at (0,0) (P4 skeleton element);
the rift crossing carves it so the *rendered* result matches the observed
post-extinction centroid (358.6, −2.8) — that displaced centroid is the P6 gate
check, not an authoring input.

## Great Rift spine — FINAL control points

Synthesis: astronomy-reviewed seed anatomy + darkness-ridge traces + USER visual
review (2026-07-09), which corrected two things: (a) on the Cygnus side the lane runs
BELOW the Cygnus cloud (b ≈ −1..−2.5 for ℓ 80→59 — the low-corridor retrace confirms;
the first trace rode the cloud's top edge); (b) the lane does not stop near ℓ 348 —
it continues along the southern band to the Coalsack (weaker, braided). The lane
braids into parallel strands mid-band, so no single automated ridge is authoritative;
P6's silhouette gate against the panorama is the final arbiter; per-segment
width/depth are P6 tuning.

```
Cygnus start:  (85,+2.5) (80,-1.0) (72,-2.0) (62,-2.2) (55,+0.5) (48,+1.5)
mid + core:    (36,+2.5) (26,+4.0) (16,+5.0) (6,+3.5) (0,+2.5) (354,+1.5)
southern ext.: (348,+2.0) (340,0.0) (332,+2.5) (322,+2.5) (312,-1.0)
               (304,-1.8 — merges into the Coalsack ellipse)   [weaker tau]
```

ρ Oph / Dark River extension (traced dark blob at (353.1,+16.9), ~6.0×5.6):

```
(16,+5.0) -> (5,+9.0) -> (353,+17.0)
```

Secondary dark features: Pipe analog ~(0,+4.5); Coalsack (see landmark row).

## Longitude profile — P4's curve data (blurred map)

`[ℓ, band peak luma, peak-b, FWHM half-thickness (deg), sky floor luma]` every 5°:

```
[0,190,-2.8,4.8,16]   [5,145,-3.3,5.3,16]   [10,110,-3,9.6,16]   [15,92,-1.5,6.9,15]
[20,77,-3.3,5.3,15]   [25,79,-2.5,4.3,16]   [30,60,-3,4.4,15]    [35,66,-3.3,4.1,16]
[40,66,-5,4.4,16]     [45,73,-4,4.1,15]     [50,72,-4,4.4,15]    [55,62,-4.3,7.5,14]
[60,63,3.5,4.9,14]    [65,68,3.8,5.5,15]    [70,74,2.8,5.1,15]   [75,56,2.5,9,14]
[80,48,2.8,10.1,13]   [85,67,-2,6.8,13]     [90,62,-4,5,13]      [95,69,-4.3,5.1,14]
[100,64,-4,5.3,15]    [105,51,-4.3,5.3,15]  [110,43,-7.3,6.3,16] [115,53,-2.5,6,17]
[120,50,-5,5.6,18]    [125,53,-4,5.9,15]    [130,56,-5,6.1,14]   [135,41,0,7.9,14]
[140,36,1.3,8.3,14]   [145,36,-8,8.5,14]    [150,36,-3.3,8.1,13] [155,38,0,7.8,13]
[160,50,-2.8,6,14]    [165,55,-1.3,5.4,15]  [170,57,-2.8,6.4,13] [175,57,0.5,6,15]
[180,30,-0.3,6.5,7]   [185,54,-0.3,7.3,16]  [190,49,1,7.8,17]    [195,46,-2.8,8.6,18]
[200,56,-3.3,7.4,18]  [205,57,-0.5,6.9,20]  [210,64,-1.3,7.1,17] [215,69,0.3,7,17]
[220,68,1.3,6.8,16]   [225,73,0.8,6.8,16]   [230,71,-2.5,7.3,16] [235,77,0.3,7.4,15]
[240,79,1,7.3,16]     [245,72,1.3,7.4,15]   [250,75,1,7,17]      [255,61,-4.5,8.3,17]
[260,71,-3.3,7.1,17]  [265,72,-3.3,7,17]    [270,67,-3,6.9,16]   [275,64,-3.5,7.1,16]
[280,85,-2.5,6.1,17]  [285,111,0,5.3,16]    [290,95,2,6.9,15]    [295,94,1.3,6.3,16]
[300,90,-1.8,7,17]    [305,106,-0.3,6.4,18] [310,100,-1,7.4,18]  [315,83,-0.8,8.9,17]
[320,99,-2,8.3,18]    [325,111,-1.3,7.6,19] [330,116,-1.3,5.5,19][335,97,-4,7.6,20]
[340,107,-4.3,8.5,20] [345,115,-3.5,8.8,20] [350,135,-4.3,5.1,18][355,156,-3.5,5.3,16]
```

Reading: core 190 → anticenter 30 (6.3:1 range); mid-band FWHM inflated where the
rift splits the band (ℓ 55–85 shows peak-b flipping above/below the lane — the P4
skeleton should NOT chase peak-b there; the rift explains it in P6). The dim
northern stretch ℓ 105–155 (36–55) and southern brightening 280–350 (85–135) are
skeleton-profile features, not landmarks.

## H-II accents (P10, unchanged seeds)

Lagoon ~(6,−1); Carina ~(287,−1); North America region ~(85,−1).

## P4 handoff

- [x] All rows TRACED; anchors + ownership split recorded above
- [ ] P4: fit the skeleton's longitude curve to the profile table (Buffer C at 70%
      of blurred values), vertical profile from FWHM column
- [ ] P5: author landmarks from the traced table (peak − bg = additive weight)
- [ ] P6: rift from the spine control points; silhouette gate vs panorama;
      bulge displaced-centroid check (④)
