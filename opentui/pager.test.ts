import { describe, expect, test } from "bun:test";
import { type PageView, pagerFor } from "./pager.ts";

/** A view that is only what the core's MdViewApi says: headings() with rows, scrollTop, scrollTo, scrollToHeading. */
function fake(rows: number[]) {
  const log: string[] = [];
  let top = 0;
  const view: PageView = {
    scrollTop: () => top,
    scrollTo: (n) => {
      top = n;
      log.push(`to ${n}`);
    },
    headings: () => rows.map((row, index) => ({ index, level: 1, text: `H${index}`, row })),
    scrollToHeading: (t) => {
      const h = rows[Number(t)];
      if (h === undefined) return false;
      top = h;
      log.push(`heading ${t}`);
      return true;
    },
  };
  return { view, log };
}

describe("pager over the core's heading api", () => {
  test("rows come from headings(), the position from scrollTop()", () => {
    const { view } = fake([0, 10, 20]);
    const p = pagerFor(() => view, () => undefined);
    expect(p.rows()).toEqual([0, 10, 20]);
    expect(p.top()).toBe(0);
  });

  test("scrollToHeading and scrollTo go through the view (it clamps)", () => {
    const { view, log } = fake([0, 10, 20]);
    const p = pagerFor(() => view, () => undefined);
    p.scrollToHeading(1);
    p.scrollTo(7);
    expect(log).toEqual(["heading 1", "to 7"]);
    expect(p.top()).toBe(7);
  });

  test("a short list from the view (a kept block was not recorded) is not trusted when the tree has them all", () => {
    const { view, log } = fake([10, 20]); // the page has three headings; the view lists two
    const tree = {
      y: 0,
      blocks: [0, 10, 20].map((y) => ({ kind: "heading", renderable: { y } })),
      getChildren: () => [] as unknown[],
    };
    const p = pagerFor(() => view, () => ({ getChildren: () => [tree] }));
    expect(p.rows()).toEqual([10, 20]);
    expect(p.rows(3)).toEqual([0, 10, 20]);
    p.scrollToHeading(0, 3);
    expect(log).toEqual(["to 0"]);
    p.scrollToHeading(1, 2);
    expect(log).toEqual(["to 0", "heading 1"]);
  });

  test("no view yet: no rows, scrolling does nothing", () => {
    const p = pagerFor(() => null, () => undefined);
    expect(p.rows()).toEqual([]);
    expect(p.top()).toBe(0);
    p.scrollTo(3);
    p.scrollToHeading(0);
  });
});

describe("pager on a core without the heading api (the renderer tree)", () => {
  // the shapes the fallback looks for: a scrollbox, and the markdown renderable with its blocks
  const box = { scrollTop: 4, scrollHeight: 100, viewport: { height: 10 }, scrollTo(n: number) { this.scrollTop = n; }, getChildren: () => [] as unknown[] };
  const md = {
    y: 2,
    blocks: [
      { kind: "heading", renderable: { y: 2 } },
      { kind: "paragraph", renderable: { y: 4 } },
      { kind: "heading", renderable: { y: 12 } },
    ],
    getChildren: () => [] as unknown[],
  };
  const root = { getChildren: () => [box, md] };

  test("rows are the heading blocks' offsets from the page's top", () => {
    const p = pagerFor(() => null, () => root);
    expect(p.rows()).toEqual([0, 10]);
    expect(p.top()).toBe(4);
  });

  test("scrollToHeading scrolls the scrollbox to that row, within its range", () => {
    const p = pagerFor(() => null, () => root);
    p.scrollToHeading(1);
    expect(box.scrollTop).toBe(10);
    p.scrollTo(500);
    expect(box.scrollTop).toBe(90);
    p.scrollToHeading(9);
    expect(box.scrollTop).toBe(90);
  });

  test("a view object without headings() (an older core) is not used", () => {
    const old = { scrollTop: () => 0, scrollTo: () => {} } as unknown as PageView;
    const p = pagerFor(() => old, () => root);
    expect(p.rows()).toEqual([0, 10]);
  });
});
