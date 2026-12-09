// ============================================================================
// BUFFER C — diffuse galaxy light (HDR). P4: the skeleton glow (thick halo +
// thin ridge × along-band curve + bulge + nucleus), neutral color. P5: the
// landmark star clouds, added post-extinction (photo-measured weights).
// P6: rift + broad dust — skeleton × exp(-tau) + Puppis glow patch.
// Later phases: dust texture (P7), mottling (P8), color (P10). Previous
// implementation for reference: v2/Buffer C.glsl.
// ============================================================================

#if GALAXY_PHASE >= 4

vec3 evalGalaxyDiffuse(vec2 lonLat)
{
    float skel = 0.0;
#if PHASE_ENABLE_4
    skel += evalGalaxySkeleton(lonLat);  // P4 layer (harness "layers" toggle)
#endif
    float lum = skel;
#if GALAXY_PHASE >= 6 && PHASE_ENABLE_6
    // P6: extinction on the SKELETON ONLY (the landmarks below are
    // photo-measured = already post-extinction; sky/airglow live in
    // Buffer A, untouchable from here). Dust only ever removes light —
    // skel == 0 (outside the lat window, or P4 layer hidden) skips the
    // tau eval entirely: extinguishing nothing is nothing.
    lum = skel > 0.0 ? skel * exp(-evalDustTau(lonLat)) : 0.0;
    lum += evalPuppisPatch(lonLat);      // measured visible emission (Gum
                                         // region) — added like a landmark
#endif
#if GALAXY_PHASE >= 5 && PHASE_ENABLE_5
    lum += evalGalaxyLandmarks(lonLat);  // P5 layer: landmark star clouds
#endif
    return vec3(lum);   // neutral gray until P10 colors the light
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    GalaxyFrame frame = initGalaxyFrame();
    vec2 lonLat;

#if SHOW_DEBUG && (DEBUG_MODE == DEBUG_MAP_MODE)
    // Map mode: render the field in the reference panorama's projection,
    // ignoring camera and celestial rotation (galaxy is fixed in that frame).
    lonLat = mapLonLatFromFrag(fragCoord, iResolution);
#if GALAXY_PHASE >= 6 && PHASE_ENABLE_6
    // P6 debug views (map-mode-only branch: zero cost in perspective;
    // driven by the topbar debug dropdown via the hidden P6_SHOW_TAU):
    // 1 tau heatmap (TOTAL) | 2 band dust on white | 3 removed light in
    // red | 4 control field (blended body, no carve) | 5 envelope alone |
    // 6 void ovals alone (red on white) | 7 density OVALS alone (ink,
    // pre-blend) | 8 traced accents (ink) | 9 noise field | 10 density
    // FROM NOISE alone (ink — the P6_DBODY experiment component).
    // All views read ONE shared riftEval instance (compile-size budget).
    if (P6_SHOW_TAU > 0.5)
    {
        int mode = int(P6_SHOW_TAU + 0.5);
        RiftField F = riftEval(lonLat);
        if (mode == 1)
        {
            float t = F.tau / 3.0;
            fragColor = toFrag(vec3(saturate(1.5 * t),
                                    saturate(1.5 * t - 0.4),
                                    saturate(3.0 * t - 2.4)));
        }
        else if (mode == 2)
        {
            // BAND dust only (wing excluded: invisible in the render,
            // reads as fake columns on white). x2.2 = display contrast
            // so shapes saturate like the Gaia map; levels are judged
            // by the gate + the render, not here.
            fragColor = toFrag(vec3(0.85 * exp(-2.2 * max(F.tau - F.wingTau, 0.0))));
        }
        else if (mode == 3)
        {
            float skel = 0.0;
#if PHASE_ENABLE_4
            skel += evalGalaxySkeleton(lonLat);
#endif
            float lit = 0.0;
#if GALAXY_PHASE >= 5 && PHASE_ENABLE_5
            lit += evalGalaxyLandmarks(lonLat);
#endif
            float keep = exp(-F.tau);
            fragColor = toFrag(vec3(skel * keep + evalPuppisPatch(lonLat) + lit)
                             + vec3(1.0, 0.07, 0.05) * (skel * (1.0 - keep)));
        }
        else if (mode == 4)   // the control field: mean depth, no noise
        {
            float D = max(P6_DEPTH, 0.0) * (F.body + F.fb) * F.env * F.vm;
            fragColor = toFrag(vec3(0.85 * exp(-2.2 * D)));
        }
        else if (mode == 5)   // envelope alone: white plateau between the
                              // user's lines, black beyond them
            fragColor = toFrag(vec3(0.85 * F.env));
        else if (mode == 6)   // void ovals alone: red on white paper
            fragColor = toFrag(mix(vec3(0.85), vec3(0.9, 0.12, 0.08),
                                   1.0 - F.vm));
        // component views (7/8/10) show each body AS THE RENDER WEIGHTS
        // IT: envelope + voids applied, isolated per component (user
        // ruling — a raw component view kept reading as "the masks do
        // nothing"). Only the carve-noise view (9) stays raw: it is a
        // texture field, not a dust body.
        else if (mode == 7)   // density OVALS (pre-blend) x masks, as ink
        {
            float dl7 = degrees(wrapLonDistance(lonLat.x, 0.0));
            fragColor = toFrag(vec3(0.85 * exp(-2.2 * F.env * F.vm
                * riftDensityField(dl7, degrees(lonLat.y)))));
        }
        else if (mode == 8)   // traced accents x masks, as ink
            fragColor = toFrag(vec3(0.85 * exp(-2.2 * F.env * F.vm * F.fb)));
        else if (mode == 9)   // the raw carve-noise field
            fragColor = toFrag(vec3(saturate(riftNoiseField(lonLat))));
        else                  // 10: density FROM NOISE x masks, as ink
            fragColor = toFrag(vec3(0.85 * exp(-2.2 * F.env * F.vm
                * riftNoiseBodyTau(lonLat, degrees(lonLat.y)))));
        return;
    }
#endif
#else
    Camera camera = initCamera(fragCoord, iResolution, iMouse);
    CelestialSphere celestial = initCelestialSphere(camera, iTime);
    lonLat = galacticLonLat(frame, celestial.rotatedRay);
#endif

    fragColor = toFrag(evalGalaxyDiffuse(lonLat));
}

#else // GALAXY_PHASE < 4: stub (black) — the P2 acceptance state

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    fragColor = vec4(0.0, 0.0, 0.0, 1.0);
}

#endif
