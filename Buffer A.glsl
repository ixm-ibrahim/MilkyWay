// ============================================================================
// BUFFER A — sky background + airglow (P2). Outputs HDR radiance.
// World-frame: fixed to the ground, does NOT rotate with the stars.
// Ported from v2; colors re-expressed as level × luminance-normalized chroma
// so the tuning panel's hue knobs never move brightness.
// ============================================================================

#if GALAXY_PHASE >= 2

vec3 evalSkyBackground(vec3 dirWorld)
{
    vec3 zenith  = levelChroma(SKY_ZENITH_L,
                               vec3(SKY_ZENITH_R, SKY_ZENITH_G, SKY_ZENITH_B));
    vec3 horizon = levelChroma(SKY_HORIZON_L,
                               vec3(SKY_HORIZON_R, SKY_HORIZON_G, SKY_HORIZON_B));
    vec3 airglow = levelChroma(SKY_AIRGLOW_L,
                               vec3(SKY_AIRGLOW_R, SKY_AIRGLOW_G, SKY_AIRGLOW_B));

    // altitude: 0 at horizon, 1 at zenith (clamped below the horizon)
    float altitude = max(0.0, dot(dirWorld, AXIS_UP));

    // base floor: darkest overhead, hazier toward the horizon.
    // pow exponent guarded: the panel never clamps values, the shader does —
    // out-of-range drags must not reach pow(0, <=0) (undefined -> magenta).
    float blend = pow(altitude, max(SKY_GRADIENT_POW, 1e-3));
    vec3 sky = mix(horizon, zenith, blend);

    // airglow: a faint emission band peaking slightly above the horizon.
    // tightness guarded >= 0: a negative drag would explode the gaussian.
    float d = altitude - SKY_AIRGLOW_CENTER;
    sky += airglow * exp(-(d * d) * max(SKY_AIRGLOW_TIGHTNESS, 0.0));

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

#else // GALAXY_PHASE < 2: pre-foundation stub (black)

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    fragColor = vec4(0.0, 0.0, 0.0, 1.0);
}

#endif
