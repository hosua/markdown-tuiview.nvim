// What the preview needs from the rendered page: where its headings are, where the view is, and how
// to move it. The core's MdView answers that itself (`viewRef`: headings(), scrollTop(), scrollTo(),
// scrollToHeading()). A core older than that does not, and then the renderer tree is searched for the
// scrollbox and the markdown renderable by their shape, as this app did before the api existed. The tree
// is also the second opinion when the api's list is short: after a page update MdView (wave F) has not
// recorded a heading whose block it kept, so `headings()` can lack the first one (core request, see the report).
// No renderer import in here, so `bun test opentui/` runs it.

/** The part of the core's `MdViewApi` the preview uses. */
export interface PageView {
  scrollTop(): number;
  scrollTo(row: number): void;
  headings(): { row: number }[];
  scrollToHeading(target: number | string): boolean;
}

export interface Pager {
  /**
   * The row each of the page's top-level headings is drawn on, in reading order (empty before the first frame).
   * `expect` is how many the page has (from its source): a list of another length is not trusted when
   * the renderer tree has a list of that length.
   */
  rows(expect?: number): number[];
  /** The first visible row. */
  top(): number;
  /** Scroll so `row` is the first visible one (kept within the page). */
  scrollTo(row: number): void;
  /** Scroll to the heading at this position in `rows(expect)`; nothing happens when there is none. */
  scrollToHeading(index: number, expect?: number): void;
}

// biome-ignore lint/suspicious/noExplicitAny: renderables are found by their shape
type Node = any;

function find(node: Node, pred: (n: Node) => boolean): Node | undefined {
  if (!node) return undefined;
  if (pred(node)) return node;
  for (const c of node.getChildren?.() ?? []) {
    const hit = find(c, pred);
    if (hit) return hit;
  }
  return undefined;
}

const isScrollbox = (n: Node) => typeof n.scrollTo === "function" && typeof n.scrollHeight === "number" && !!n.viewport;
const isMarkdown = (n: Node) => Array.isArray(n.blocks) && typeof n.y === "number";

const hasApi = (v: PageView | null): v is PageView => !!v && typeof v.headings === "function" && typeof v.scrollToHeading === "function";

/**
 * @param view the MdView's api while it is shown (a `viewRef.current`), else null
 * @param root the renderer's root, for a core whose view has no heading api
 */
export function pagerFor(view: () => PageView | null, root: () => Node): Pager {
  const tree = (): number[] => {
    const md = find(root(), isMarkdown);
    if (!md) return [];
    return md.blocks.filter((b: Node) => b.kind === "heading" && b.renderable).map((b: Node) => b.renderable.y - md.y);
  };
  const api = (): number[] | undefined => {
    const v = view();
    return hasApi(v) ? v.headings().map((h) => h.row) : undefined;
  };
  const pager: Pager = {
    rows(expect) {
      const a = api();
      if (a && (expect === undefined || a.length === expect)) return a;
      const t = tree();
      return !a || t.length === expect ? t : a;
    },
    top() {
      const v = view();
      if (hasApi(v)) return v.scrollTop();
      return find(root(), isScrollbox)?.scrollTop ?? 0;
    },
    scrollTo(row) {
      const v = view();
      if (hasApi(v)) return v.scrollTo(row);
      const b = find(root(), isScrollbox);
      if (b) b.scrollTo(Math.max(0, Math.min(row, Math.max(0, b.scrollHeight - b.viewport.height))));
    },
    scrollToHeading(index, expect) {
      const v = view();
      if (hasApi(v) && (expect === undefined || v.headings().length === expect)) {
        v.scrollToHeading(index);
        return;
      }
      const row = pager.rows(expect)[index];
      if (row !== undefined) pager.scrollTo(row);
    },
  };
  return pager;
}
