// ============================================================================
// BUFFER D — post. HDR composite -> displayTransform -> LDR out.
// The transform itself (exposure slot, ACES, gamma, post-gamma dither) lives
// in Common and is FROZEN as of P2. This pass only composites and (from P11)
// adds bloom.
// iChannel0 = Buffer A (sky), iChannel1 = Buffer B (stars), iChannel2 = Buffer C (galaxy)
// ============================================================================

#if GALAXY_PHASE >= 2

#define ENABLE_BLOOM 0   // OFF until P11 retunes it for calibrated HDR ranges

vec3 sampleHDRComposite(vec2 uv)
{
#if SHOW_DEBUG && (DEBUG_MODE == DEBUG_MAP_MODE)
    // Map mode compares Buffer C alone against the panorama (sky and stars
    // are world/perspective content) — but still through the frozen transform.
    return texture(iChannel2, uv).rgb;
#else
    return texture(iChannel0, uv).rgb
         + texture(iChannel1, uv).rgb
         + texture(iChannel2, uv).rgb;
#endif
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec2 uv = getUV(fragCoord, iResolution);
    vec3 hdr = sampleHDRComposite(uv);

#if ENABLE_BLOOM
    // P11: soft-threshold small-kernel bloom is re-ported from v1 here.
#endif

    fragColor = toFrag(displayTransform(hdr, fragCoord));
}

#else // GALAXY_PHASE < 2: pre-foundation stub (raw passthrough, no transform)

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec2 uv = fragCoord / iResolution.xy;
    vec3 hdr = texture(iChannel0, uv).rgb
             + texture(iChannel1, uv).rgb
             + texture(iChannel2, uv).rgb;
    fragColor = vec4(hdr, 1.0);
}

#endif
