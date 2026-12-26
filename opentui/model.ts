// The pure half of the preview app: the headings of the markdown source and which of them the source
// cursor is under. No renderer in here, so `bun test opentui/` runs it.

/** A heading of the source: its text and its 1-based source line. */
export interface Scanned {
  title: string;
  line: number;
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

/** The position of the heading a source cursor on `line` is under, in the page's heading list; -1 above the first. */
export function indexAtLine(heads: readonly Scanned[], line: number): number {
  let at = -1;
  for (let i = 0; i < heads.length; i++) if ((heads[i]?.line ?? Infinity) <= line) at = i;
  return at;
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
