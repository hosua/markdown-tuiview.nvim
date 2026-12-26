import { describe, expect, test } from "bun:test";
import { indexAtLine, keyAtLine, keyLabel, legendFor, sameKey, scan } from "./model.ts";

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

describe("sync", () => {
  test("a source cursor on a line is under a heading: its position in the page's list, -1 above the first", () => {
    expect(indexAtLine(src, 1)).toBe(0);
    expect(indexAtLine(src, 8)).toBe(1);
    expect(indexAtLine(src, 9)).toBe(2);
    expect(indexAtLine(src, 99)).toBe(3);
    expect(indexAtLine([], 5)).toBe(-1);
    expect(indexAtLine(src, 12)).toBe(2);
    expect(indexAtLine([{ title: "A", line: 3 }], 1)).toBe(-1);
  });
});

describe("which heading the cursor is under", () => {
  test("a key names the heading and which of its title it is", () => {
    expect(keyAtLine(src, 5)).toEqual({ title: "B", nth: 0 });
    expect(keyAtLine(src, 14)).toEqual({ title: "B", nth: 1 });
    expect(keyAtLine(src, 0)).toBeUndefined();
    expect(keyAtLine([], 4)).toBeUndefined();
  });

  test("typing a heading changes the key (the view should follow), typing in its body does not", () => {
    const before = keyAtLine(src, 10);
    expect(sameKey(before, keyAtLine(src, 11))).toBe(true);
    const typed = [...src, { title: "New", line: 17 }];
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
