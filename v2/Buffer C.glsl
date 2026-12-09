// ============================================================================
// BUFFER C — diffuse galaxy light (F5..F11). Outputs HDR radiance.
// P2: field stubs return zero -> black, but the two render paths (camera
// perspective and map mode) are wired now so every later layer lands into
// working plumbing.
// ============================================================================

// The diffuse galaxy at one galactic coordinate. P4+ fills this in:
// skeleton + landmarks shaped, dust-extincted, mottled, colored.
vec3 evalGalaxyDiffuse(vec2 lonLat)
{
    // Field terms already carry HDR units (the *_PEAK_HDR constants).
    // Extinction applies to the skeleton only: landmark luminances were
    // measured post-extinction from the reference (they ARE the bright
    // windows between the lanes).
    GalaxyField field = evalGalaxyFieldFull(lonLat);
#if GALAXY_STAGE >= 3
    // Per-channel extinction (F8): dust removes blue before red, so lane
    // edges go warm brown — on the extinction only, never on emission.
    vec3 extinction = exp(-field.dustTau * DUST_EXTINCTION_RGB);
#else
    // earlier stages: luminance-only extinction (no reddening)
    vec3 extinction = vec3(exp(-field.dustTau));
#endif
    return vec3(field.skeletonLum) * extinction + vec3(field.landmarkLum);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    GalaxyFrame frame = initGalaxyFrame();
    vec2 lonLat;

#if SHOW_DEBUG && (DEBUG_MODE == DEBUG_MAP_MODE)
    // Map mode: render the field in the reference panorama's projection,
    // ignoring camera and celestial rotation (galaxy is fixed in that frame).
    lonLat = mapLonLatFromFrag(fragCoord, iResolution);
#else
    Camera camera = initCamera(fragCoord, iResolution, iMouse);
    CelestialSphere celestial = initCelestialSphere(camera, iTime);
    lonLat = galacticLonLat(frame, celestial.rotatedRay);
#endif

    fragColor = toFrag(evalGalaxyDiffuse(lonLat));
}
