// ============================================================================
// IMAGE — final composite passthrough + debug router.
// Buffer D already applied the frozen display transform; this pass adds only
// debug overlays (which compile out when SHOW_DEBUG is 0) and the NaN guard.
// iChannel0..2 = Buffers A..C (HDR, debug use), iChannel3 = Buffer D (LDR)
// ============================================================================

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec2 uv = getUV(fragCoord, iResolution);
    vec3 ldr = texture(iChannel3, uv).rgb;

    if (isBadNumber(ldr))
    {
        fragColor = toFrag(ERROR_COLOR);
        return;
    }

    fragColor = toFrag(ldr);

#if SHOW_DEBUG
    // Camera init lives INSIDE each branch: with DEBUG_MODE == DEBUG_OFF no
    // debug work may compile in at all (drivers don't reliably DCE an unused
    // initCamera — measured +3.2 ms at 1080p when it sat outside the branches).

    #if DEBUG_MODE == DEBUG_VIEW_RAY
    {
        Camera camera = initCamera(fragCoord, iResolution, iMouse);
        fragColor = toFrag(camera.rayDirection * 0.5 + 0.5);
    }
    #endif

    #if DEBUG_MODE == DEBUG_GALACTIC_RING
    {
        Camera camera = initCamera(fragCoord, iResolution, iMouse);
        CelestialSphere celestial = initCelestialSphere(camera, iTime);
        GalaxyFrame frame = initGalaxyFrame();
        fragColor = toFrag(overlayGalacticRing(ldr, celestial.rotatedRay, frame));
    }
    #endif

    #if DEBUG_MODE == DEBUG_MAP_MODE
    {
        // Buffer D delivered Buffer C through the frozen transform in map
        // projection; add the graticule for authoring/overlay checks.
        vec3 mapColor = ldr;
        #if DEBUG_MAP_GRATICULE
            vec2 lonLat = mapLonLatFromFrag(fragCoord, iResolution);
            vec4 grat = mapGraticule(lonLat, iResolution);
            mapColor = mix(mapColor, grat.rgb, grat.a);
        #endif
        fragColor = toFrag(mapColor);
    }
    #endif
#endif
}
