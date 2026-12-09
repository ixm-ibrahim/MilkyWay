// ============================================================================
// BUFFER B — stars (F12/F13/F15). Outputs HDR radiance.
// P2: stub (black). P9 ports the v1 starfield behind a generation interface
// and couples its density to evalGalaxyFieldCheap — evaluated ONCE per pixel
// direction and shared across the whole star loop (perf constraint).
// ============================================================================

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    fragColor = toFrag(BLACK);
}
