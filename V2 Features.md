# Milky Way Shader v2 — Feature List

Locked 2026-07-09. v1 archived in `v1/` (its M0–M6 infrastructure is sound and gets
reused; the M7/M8 galaxy model is replaced).

## Scope decisions

| Decision | Choice |
|---|---|
| Look target | **Astrophoto by default**, with a master exposure control (constant/slider) that dials down to enhanced-naked-eye or strict naked-eye |
| Scene | **Pure sky + subtle horizon glow.** Day/night cycle and ground/landscape are future projects, after v2 is done |
| Fidelity | **Plausible fiction with real underlying logic.** Galactic frame, landmark placement, and star generation are parameterized so real values (true galactic orientation, catalog stars) can be plugged in later without refactoring |

## Design principles (the three v1 lessons)

1. **Structure is data, noise is texture.** The galaxy's identity — star clouds, the
   Great Rift — is hand-placed geometry in galactic (ℓ, b) coordinates with real
   *relative* anatomy. Noise only roughens and fills; it is never asked to invent
   large-scale structure. (v1 stalled because no knob setting on symmetric shapes +
   isotropic fbm contains the real Milky Way's asymmetric anatomy.)
2. **Reference in the loop.** Tuning happens against real panorama photographs via
   side-by-side render comparison — never against memory.
3. **One brightness anchor.** Layer intensities are ratios against a single
   surface-brightness scale (bulge : band : sky-floor from real photometry).
   Exposure is the only global gain and lives in post.

## Layer 0 — Plumbing (reuse from v1, trimmed)

- **F1. Camera** — mouse look, FOV zoom, pixel angular scale (zoom-stable star PSF).
- **F2. Celestial rotation** — rigid sky rotation, observer latitude.
- **F3. Galactic coordinate frame** — direction → (ℓ, b). All galaxy features authored
  in this space. Frame orientation (galactic north + center direction) is a parameter:
  artistic default now, true J2000 values later if wanted. Drops v1's rectangle-mask
  UV indirection — features gate themselves.
- **F4. HDR pipeline** — all layers linear HDR; exposure/tonemap last.

## Layer 1 — Galaxy model (new; realism lives here)

- **F5. Integrated-starlight skeleton** — thin disk + thick disk + bulge as brightness
  fields with a longitude-dependent profile: bright/wide toward the core (ℓ=0),
  dimming toward the anticenter; tilted-bar look on the bulge.
- **F6. Landmark star clouds** ★identity layer — ~8–12 bright patches (Sagittarius &
  Scutum clouds, Cygnus/Aquila patches, …) hand-placed as soft ellipses at their real
  (ℓ, b). This is most of "that's the Milky Way."
- **F7. Great Rift dust spine** — the dark rift as an explicitly traced curve
  (Cygnus → Aquila → Ophiuchus, forking near the core), applied as multiplicative
  extinction. Not hoped-for from noise.
- **F8. Dust texture + reddening** — anisotropic 2-scale fbm roughening the lanes;
  extinction removes blue before red so lane edges go warm brown, not gray.
- **F9. Star-cloud mottling** — low-frequency brightness patchiness along the band,
  brightness-only, clamped.
- **F10. Color + look model** — warm bulge, neutral-cool disk, brown dust. Master
  **exposure** knob (astrophoto default → naked-eye when lowered) plus a saturation
  knob; both top-of-control-panel constants.
- **F11. H-II accents** (optional) — 3–5 faint pink emission hints near the plane;
  fade with the look knobs.

## Layer 2 — Stars (reuse v1 + one big change)

- **F12. Deterministic starfield** — v1's cubemap-grid generator, magnitude
  distribution, PSF, blackbody color, cleaned up. Generation sits behind a single
  function interface so a catalog/texture system can replace or augment it later
  (future fidelity upgrade).
- **F13. Star–galaxy coupling** ★second biggest win — resolved star density and
  unresolved starlight sample the same density field as F5–F7: more stars in the
  band/bulge, visibly fewer inside dust lanes. Fuses stars and band into one object.
- **F15. Extinction + twinkle** — keep v1's, subtle. (F14 real-star anchors: deferred
  to the future star-system upgrade.)

## Layer 3 — Setting (minimal by decision)

- **F16. Sky floor + airglow** — keep v1's subtle horizon gradient. Zodiacal light
  optional stretch. Light pollution / ground / day-night cycle: future projects.

## Layer 4 — Post

- **F17. Exposure + filmic tonemap + dither** — keep v1's Buffer D.
- **F18. Star glare** — halos on bright stars only; consider folding into an analytic
  PSF tail so a single-pass variant stays possible.

## Layer 5 — Tuning harness (built FIRST, not last)

- **F19. Reference-driven tuning loop** — local WebGL harness emulating Shadertoy
  (iTime/iResolution/iMouse, multi-buffer channels) so root files stay pure
  copy-paste Shadertoy tabs; real panorama references compared side-by-side each
  iteration; v1's per-layer debug modes kept, trimmed. Includes an in-shader
  **galactic equirect map mode** (debug-only, compiles out to zero cost when
  SHOW_DEBUG is off) used for authoring/tuning against panoramas in the same
  projection.
- **F20. Brightness calibration** — the one-anchor ratio scheme from principle 3.
- **F21. Quality tiers + perf budget** — FAST/MED/HIGH octave & sample counts;
  measured frame-time budget.

## Delivery format

Root of repo = Shadertoy tabs, same as v1: `Common.glsl`, `Buffer A–D.glsl`,
`Image.glsl` — each file copy-pastes directly into its Shadertoy tab. The local test
harness lives in `harness/` and is never part of the paste.
