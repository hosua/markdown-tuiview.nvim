import { describe, expect, test } from "bun:test";
import { anchorOf, keyLabel, legendFor, findHeading, headingAt, join, indexAtLine, keyAtLine, lineAtTop, sameKey, scan, scrollFor } from "./model.ts";

describe("scan", () => {
  test("ATX headings with their lines; closing #s and extra spaces are dropped", () => {
    expect(scan("# A\n\ntext\n\n##  B  ##\n###\n")).toEqual([
      { title: "A", line: 1 },
      { title: "B", line: 5 },
      { title: "", line: 6 },
    ]);
  });

  test("a setext heading is the line of text, not the underline; a list item over --- is not one", () => {
    expect(scan("Title\n=====\n\nSub\n---\n")).toEqual([
      { title: "Title", line: 1 },
      { title: "Sub", line: 4 },
    ]);
    expect(scan("- item\n---\n")).toEqual([]);
    expect(scan("text\nmore\n---\n")).toEqual([]);
  });

  test("a fenced block hides its lines; a longer fence needs a longer close", () => {
    expect(scan("```sh\n# comment\n```\n# real\n~~~\n# also not\n~~~\n")).toEqual([{ title: "real", line: 4 }]);
    expect(scan("````\n```\n# in\n```\n````\n# out\n")).toEqual([{ title: "out", line: 6 }]);
  });

  test("not headings: #hashtag, seven #s, an indented code line", () => {
    expect(scan("#hashtag\n####### seven\n    # code\n")).toEqual([]);
  });
});

const src = [
  { title: "A", line: 1 },
  { title: "B", line: 5 },
  { title: "C", line: 9 },
  { title: "B", line: 13 },
];
const page = join(src, [0, 10, 20, 30]);

describe("join", () => {
  test("pairs the source's headings with the renderer's rows; a count mismatch gives nothing", () => {
    expect(page[1]).toEqual({ title: "B", line: 5, offset: 10 });
    expect(join(src, [0, 10, 20])).toEqual([]);
  });
});

describe("a patch keeps the scroll on the same heading", () => {
  test("the view stays the same rows below its heading when text is added above it", () => {
    const a = anchorOf(page, 13);
    expect(a).toMatchObject({ heading: 1, title: "B", nth: 0, below: 3 });
    const moved = join(src, [0, 14, 24, 34]);
    expect(scrollFor(a, moved, 100)).toBe(17);
  });

  test("the second of two same-titled headings is found again as the second", () => {
    const a = anchorOf(page, 31);
    expect(a).toMatchObject({ heading: 3, title: "B", nth: 1, below: 1 });
    expect(scrollFor(a, join(src, [0, 12, 22, 40]), 100)).toBe(41);
  });

  test("a renamed heading falls back to the same place; a removed last one to the last", () => {
    const a = anchorOf(page, 21);
    const renamed = join([src[0], src[1], { title: "C2", line: 9 }, src[3]] as never, [0, 10, 21, 31]);
    expect(scrollFor(a, renamed, 100)).toBe(22);
    expect(findHeading(join(src.slice(0, 2), [0, 10]), "C", 0, 2)).toBe(1);
  });

  test("above the first heading the row is kept; the result never passes the end", () => {
    const intro = join([{ title: "A", line: 3 }], [4]);
    expect(anchorOf(intro, 2)).toMatchObject({ heading: -1, below: 2 });
    expect(scrollFor(anchorOf(intro, 2), [], 1)).toBe(1);
    expect(scrollFor(anchorOf(page, 33), page, 20)).toBe(20);
  });
});

describe("sync", () => {
  test("a source cursor on a line is under a heading: its position in the page's list, -1 above the first", () => {
    expect(indexAtLine(page, 1)).toBe(0);
    expect(indexAtLine(page, 8)).toBe(1);
    expect(indexAtLine(page, 9)).toBe(2);
    expect(indexAtLine(page, 99)).toBe(3);
    expect(indexAtLine([], 5)).toBe(-1);
    expect(indexAtLine(src, 12)).toBe(2);
    expect(indexAtLine([{ title: "A", line: 3 }], 1)).toBe(-1);
  });

  test("⏎ goes to the heading the view's top is under; above the first heading, to line 1", () => {
    expect(lineAtTop(page, 25)).toBe(9);
    expect(lineAtTop(page, 0)).toBe(1);
    expect(lineAtTop(join([{ title: "A", line: 3 }], [4]), 1)).toBe(1);
    expect(headingAt(page, 30)).toBe(3);
  });
});

describe("which heading the cursor is under", () => {
  test("a key names the heading and which of its title it is", () => {
    expect(keyAtLine(page, 5)).toEqual({ title: "B", nth: 0 });
    expect(keyAtLine(page, 14)).toEqual({ title: "B", nth: 1 });
    expect(keyAtLine(page, 0)).toBeUndefined();
    expect(keyAtLine([], 4)).toBeUndefined();
  });

  test("the source's headings alone are enough (no rows needed)", () => {
    expect(keyAtLine(src, 14)).toEqual({ title: "B", nth: 1 });
  });

  test("typing a heading changes the key (the view should follow), typing in its body does not", () => {
    const before = keyAtLine(page, 10);
    expect(sameKey(before, keyAtLine(page, 11))).toBe(true);
    const typed = join([...src, { title: "New", line: 17 }], [0, 10, 20, 30, 40]);
    expect(sameKey(before, keyAtLine(typed, 17))).toBe(false);
    expect(sameKey(undefined, undefined)).toBe(true);
    expect(sameKey(undefined, before)).toBe(false);
  });
});

describe("the legend of a window that may not have the keyboard", () => {
  const items = [
    { key: "j k", desc: "move" },
    { key: "enter", desc: "jump", priority: 2 },
    { key: "q/Esc", desc: "quit", priority: 0 },
  ];

  test("with the keyboard the view's own legend is shown as it is", () => {
    expect(legendFor(true, items, "<C-w>m")).toEqual(items);
  });

  test("without it no key that does nothing is listed: only the one that brings the keyboard here", () => {
    expect(legendFor(false, items, "<C-w>m")).toEqual([{ key: "C-w m", desc: "focus", priority: 0 }]);
    expect(legendFor(false, items, undefined)).toEqual([]);
  });

  test("a key is written the way the legend draws keys: no angle brackets", () => {
    expect(keyLabel("<C-w>m")).toBe("C-w m");
    expect(keyLabel("<C-w>w")).toBe("C-w w");
    expect(keyLabel("gp")).toBe("gp");
    expect(keyLabel("<leader>m")).toBe("leader m");
  });
});
