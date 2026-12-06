// The pure half of the preview app: the headings of the page (from its markdown source), where the
// view sits relative to them, and where to scroll after the page changes or the source cursor
// moves. No renderer in here, so `bun test opentui/` runs it.

/** A heading of the source: its text and its 1-based source line. */
export interface Scanned {
  title: string;
  line: number;
}

/** A heading of the rendered page: the source's, plus the row it starts on (from the page's top). */
export interface Head extends Scanned {
  offset: number;
}

/** Where the view was: under which heading, and how many rows below it. `heading` is -1 above the first one. */
export interface Anchor {
  heading: number;
  title: string;
  /** Which heading of that title this is (two sections can share a title). */
  nth: number;
  below: number;
}

const ATX = /^ {0,3}#{1,6}(?:[ \t]+(.*?))?(?:[ \t]+#+)?[ \t]*$/;
const SETEXT = /^ {0,3}(?:=+|-+)[ \t]*$/;
const FENCE = /^ {0,3}(`{3,}|~{3,})/;

/**
 * The top-level headings of a markdown source, in order: `# Title` (closing `#`s dropped) and a single
 * line of text over `===` or `---`. Lines inside a fenced code block are not headings.
 */
export function scan(text: string): Scanned[] {
  const lines = text.split("\n");
  const out: Scanned[] = [];
  let fence: string | undefined;
  for (let i = 0; i < lines.length; i++) {
    const l = lines[i] ?? "";
    const f = FENCE.exec(l);
    if (fence) {
      if (f && (f[1] ?? "")[0] === fence[0] && (f[1] ?? "").length >= fence.length && l.trim() === (f[1] ?? "")) fence = undefined;
      continue;
    }
    if (f) {
      fence = f[1];
      continue;
    }
    const a = ATX.exec(l);
    if (a) {
      out.push({ title: (a[1] ?? "").trim(), line: i + 1 });
      continue;
    }
    const prev = lines[i - 1] ?? "";
    const before = lines[i - 2] ?? "";
    if (SETEXT.test(l) && prev.trim() !== "" && before.trim() === "" && !ATX.test(prev) && !/^ {0,3}(?:[-*+]|\d+[.)])\s|^ {0,3}>/.test(prev))
      out.push({ title: prev.trim(), line: i });
  }
  return out;
}

/**
 * The page's headings: the source's, each with the row of the rendered heading block. The two lists
 * come from different places (the source text, the renderer), so when their lengths differ (a heading
 * inside a quote or a list is a block too) nothing can be matched and the result is empty.
 */
export function join(scanned: readonly Scanned[], offsets: readonly number[]): Head[] {
  if (scanned.length !== offsets.length) return [];
  return scanned.map((s, i) => ({ ...s, offset: offsets[i] ?? 0 }));
}

/** The heading the row `top` sits under (the last one that starts at or above it), or -1 above the first. */
export function headingAt(heads: readonly Head[], top: number): number {
  let at = -1;
  for (let i = 0; i < heads.length; i++) if ((heads[i]?.offset ?? Infinity) <= top) at = i;
  return at;
}

/** Remember where the view is, as a heading and the rows below it, so a changed page can put it back. */
export function anchorOf(heads: readonly Head[], top: number): Anchor {
  const i = headingAt(heads, top);
  const h = heads[i];
  if (!h) return { heading: -1, title: "", nth: 0, below: top };
  const nth = heads.slice(0, i).filter((x) => x.title === h.title).length;
  return { heading: i, title: h.title, nth, below: top - h.offset };
}

/** The index of the heading an anchor means in a changed page: the same title (and which of them), else the same place. */
export function findHeading(heads: readonly Head[], title: string, nth: number, index: number): number {
  const same = heads.map((h, i) => (h.title === title ? i : -1)).filter((i) => i >= 0);
  const hit = same[nth] ?? same[same.length - 1];
  if (hit !== undefined) return hit;
  return Math.min(index, heads.length - 1);
}

/** The row to scroll to so the anchor's heading is where it was, `below` rows from the view's top. */
export function scrollFor(a: Anchor, heads: readonly Head[], max: number): number {
  const keep = Math.max(0, Math.min(a.below, max));
  if (a.heading < 0) return keep;
  const h = heads[findHeading(heads, a.title, a.nth, a.heading)];
  return h ? Math.max(0, Math.min(h.offset + a.below, max)) : keep;
}

/** The position of the heading a source cursor on `line` is under, in the page's heading list; -1 above the first. */
export function indexAtLine(heads: readonly Scanned[], line: number): number {
  let at = -1;
  for (let i = 0; i < heads.length; i++) if ((heads[i]?.line ?? Infinity) <= line) at = i;
  return at;
}

/** The source line a ⏎ in the preview goes to: the heading the view's top row is under, else the first line. */
export function lineAtTop(heads: readonly Head[], top: number): number {
  return heads[headingAt(heads, top)]?.line ?? 1;
}

/** A heading named so that it survives edits: its text, and which of the headings with that text it is. */
export interface Key {
  title: string;
  nth: number;
}

/** The heading a source cursor on `line` is under, as a Key; undefined above the first heading. */
export function keyAtLine(heads: readonly Scanned[], line: number): Key | undefined {
  const at = indexAtLine(heads, line);
  const h = heads[at];
  if (!h) return undefined;
  return { title: h.title, nth: heads.slice(0, at).filter((x) => x.title === h.title).length };
}

export function sameKey(a: Key | undefined, b: Key | undefined): boolean {
  return a === b || (!!a && !!b && a.title === b.title && a.nth === b.nth);
}

/** One key of a legend. */
export interface LegendItem {
  key: string;
  desc: string;
  priority?: number;
}

/** A key as the legend draws it: `<C-w>m` is `C-w m` (the legend has no angle brackets). */
export function keyLabel(key: string): string {
  return key.replace(/<([^>]+)>/g, "$1 ").trim();
}

/**
 * The legend to show. A window that does not have the keyboard ignores every key, so it lists none of
 * them (rule 07: a key that does nothing is not listed) and says only how to bring the keyboard here.
 */
export function legendFor(focused: boolean, items: LegendItem[], focusKey: string | undefined): LegendItem[] {
  if (focused) return items;
  return focusKey ? [{ key: keyLabel(focusKey), desc: "focus", priority: 0 }] : [];
}
