/**
 * How a search or a portrait marks each tree. The marks sit in a small texture, one texel a tree,
 * that the bark and leaf shaders read (Trees.tsx), so a keystroke in the search box writes a byte
 * a tree and no leaf or bark vertex.
 */

/** No search. */
export const MARK_NONE = 0;
/** The search finds it, or it is a portrait's subject: its leaves are a little brighter. */
export const MARK_FOUND = 1;
/** The search passes it over: dark bark, and leaves shrunk to DIM_LEAF. */
export const MARK_DIM = 2;
/** A portrait shows another tree: no leaves. */
export const MARK_HIDDEN = 3;

/** A passed-over tree's bark, as a fraction of its color, and its leaves, of their size. */
export const DIM_BARK = 0.45;
export const DIM_LEAF = 0.15;
/** What a found tree's leaves gain in saturation and in lightness. */
export const FOUND_SATURATION = 0.05;
export const FOUND_LIGHTNESS = 0.08;

/**
 * Writes every tree's mark, spread over a byte's range for a normalized texture.
 *
 * :param out: One byte a tree.
 * :param match: The trees found, or null with no search.
 * :param portrait: Whether a portrait is up, which hides the others rather than dimming them.
 */
export function writeMarks(out: Uint8Array, match: ReadonlySet<number> | null, portrait: boolean) {
  const missed = portrait ? MARK_HIDDEN : MARK_DIM;
  for (let i = 0; i < out.length; i++) out[i] = 85 * (match === null ? MARK_NONE : match.has(i) ? MARK_FOUND : missed);
}

/**
 * GLSL. `treeMark` reads a tree's mark; `leafShare` is a leaf's size under it, where `kept` says the
 * season keeps the leaf (a passed-over tree shows all its leaves, small); `foundLeaf` is three's
 * Color.offsetHSL with the hue left alone, which moves each channel in proportion about the lightness.
 */
export const TREE_MARK_GLSL = `
  attribute float treeIndex; uniform highp sampler2D treeMarks;
  int treeMark() { return int(texelFetch(treeMarks, ivec2(int(treeIndex + 0.5), 0), 0).r * 3.0 + 0.5); }
  float leafShare(int mark, bool kept) {
    return mark == ${MARK_DIM} ? ${DIM_LEAF.toFixed(3)} : mark == ${MARK_HIDDEN} || !kept ? 0.0 : 1.0;
  }
  vec3 foundLeaf(vec3 c) {
    float hi = max(c.r, max(c.g, c.b)), lo = min(c.r, min(c.g, c.b));
    float light = (hi + lo) * 0.5, chroma = hi - lo;
    if (chroma < 1e-5) return min(c + ${FOUND_LIGHTNESS.toFixed(3)}, 1.0);
    float saturation = min(chroma / (1.0 - abs(2.0 * light - 1.0)) + ${FOUND_SATURATION.toFixed(3)}, 1.0);
    float lighter = min(light + ${FOUND_LIGHTNESS.toFixed(3)}, 1.0);
    return lighter + (c - light) / chroma * saturation * (1.0 - abs(2.0 * lighter - 1.0));
  }
`;
