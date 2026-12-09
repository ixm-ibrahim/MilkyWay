// ============================================================================
// BUFFER A — sky background + airglow (F16). Outputs HDR radiance.
// World-frame: fixed to the ground, does NOT rotate with the stars.
// Ported from v1 (M3), intensities re-expressed against the F20 anchor.
// ============================================================================

vec3 evalSkyBackground(vec3 dirWorld)
{
    // altitude: 0 at horizon, 1 at zenith (clamped below the horizon)
    float altitude = max(0.0, dot(dirWorld, AXIS_UP));

    // base floor: darkest overhead, hazier toward the horizon
    vec3 sky = mix(SKY_HORIZON_HDR, SKY_ZENITH_HDR, pow(altitude, 0.4));

    // airglow: a faint emission band peaking slightly above the horizon
    float d = altitude - SKY_AIRGLOW_CENTER;
    sky += SKY_AIRGLOW_HDR * exp(-(d * d) * SKY_AIRGLOW_TIGHTNESS);

    return sky;
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
#if SHOW_DEBUG && (DEBUG_MODE == DEBUG_MAP_MODE)
    // Map mode is galactic-space; the world-frame sky is excluded from it.
    fragColor = toFrag(BLACK);
    return;
#endif

    Camera camera = initCamera(fragCoord, iResolution, iMouse);
    fragColor = toFrag(evalSkyBackground(camera.rayDirection));
}
