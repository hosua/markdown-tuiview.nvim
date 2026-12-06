// The live markdown preview as an OpenTUI app (`ui.app`): the core's MdView in a float, fed by
// Lua over events. Lua owns the buffer; this file owns what is on screen.
//
// Events from Lua (`h:emit`):
//   content { text }     the buffer's text changed: show it, keeping the view on the same heading
//   heading { line }     the source cursor moved to this 1-based line: show the heading it is under
// Handlers in Lua (`app.call`):
//   goto_line { line }   ⏎: the source window goes to this line (the heading at the top of the view)
//   focus_source {}      e: the cursor goes back to the source window
//   link { href }        ⏎ on a chosen link: a web link opens in the browser, a file in the source window
//
// Standalone (`opentui-nvim app opentui/preview.tsx --args-file=…`) every call rejects and no
// event comes, so the frame tests pass `args.test`: `E` shows `test.after` as an edit and `F`
// moves the source cursor to `test.line`. Both keys exist only when `args.test` does.
import { useRenderer } from "@opentui/react";
import { AppWindow, useApp, useAppEvent } from "opentui-nvim/app";
import type { PriorityItem } from "opentui-nvim/legend";
import { type MdKey, MdView } from "opentui-nvim/mdview";
import { useRef, useState } from "react";
import { type Anchor, anchorOf, type Head, join, lineAtTop, rowForLine, scan, scrollFor } from "./model.ts";

export interface PreviewArgs {
  md: string;
  /** Follow the source cursor with the view (`s` toggles). Default true. */
  sync?: boolean;
  test?: { after?: string; line?: number };
}

// biome-ignore lint/suspicious/noExplicitAny: renderables are found by their shape, see `find`
type Node = any;

/** The first renderable under `node` (itself included) that `pred` accepts. MdView does not hand its scrollbox out. */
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

/** The legend with one ⏎: MdView lists `⏎ follow` once a link is chosen, and our own ⏎ then does that. */
function oneEnter(items: PriorityItem[]): PriorityItem[] {
  return items.some((i) => i.key === "enter" && i.desc === "follow") ? items.filter((i) => !(i.key === "enter" && i.desc === "jump")) : items;
}

function Preview({ args }: { args: PreviewArgs }) {
  const app = useApp();
  const renderer = useRenderer();
  const [content, setContent] = useState(args.md);
  const [sync, setSync] = useState(args.sync !== false);
  const [legend, setLegend] = useState<PriorityItem[]>([]);
  const text = useRef(content);
  text.current = content;
  const syncOn = useRef(sync);
  syncOn.current = sync;
  const shown = useRef("");

  const box = () => find(renderer.root, isScrollbox);
  const max = (b: Node) => Math.max(0, b.scrollHeight - b.viewport.height);
  /** The page's headings with the rows they are drawn on (empty while the renderer and the source disagree). */
  const heads = (): Head[] => {
    const md = find(renderer.root, isMarkdown);
    if (!md) return [];
    const rows: number[] = md.blocks.filter((b: Node) => b.kind === "heading" && b.renderable).map((b: Node) => b.renderable.y - md.y);
    return join(scan(shown.current), rows);
  };
  const scrollToRow = (row: number) => {
    const b = box();
    if (b) b.scrollTo(Math.max(0, Math.min(row, max(b))));
  };

  /**
   * Keep the view on the heading it was on once the new text is drawn. Rows are known only after the
   * frame that lays the new blocks out, so look after each of the next few frames (not on a timer: a
   * test renderer has no clock) until the renderer holds the new text and its headings line up.
   */
  const restore = (a: Anchor, next: string) => {
    let frames = 0;
    const done = () => queueMicrotask(() => renderer.removePostProcessFn(look));
    const look = () => {
      if (text.current !== next) return done();
      const md = find(renderer.root, isMarkdown);
      const b = box();
      shown.current = next;
      const h = md && md.content === next ? heads() : [];
      if (b && h.length > 0) {
        const row = scrollFor(a, h, max(b));
        if (row !== b.scrollTop) b.scrollTo(row);
      }
      if (++frames >= 6) done();
    };
    renderer.addPostProcessFn(look);
    renderer.requestRender();
  };

  const show = (next: string) => {
    const b = box();
    if (next === text.current) return;
    const a = anchorOf(heads(), b?.scrollTop ?? 0);
    text.current = next;
    setContent(next);
    restore(a, next);
  };
  const follow = (line: number) => {
    if (!syncOn.current) return;
    shown.current = text.current;
    scrollToRow(rowForLine(heads(), line));
  };

  useAppEvent<{ text: string }>("content", (p) => show(String(p.text)));
  useAppEvent<{ line: number }>("heading", (p) => follow(Number(p.line)));

  const problem = (e: Error) => app.setTitle(e.message, { danger: true });
  const call = (handler: string, payload: object) => void app.call(handler, payload).catch(problem);

  shown.current = shown.current || args.md;
  const keys: MdKey[] = [
    // the key is `return` to bind and `enter` to list (the legend draws it as ⏎): one table entry each
    {
      key: "return",
      desc: "",
      hidden: true,
      run: (api) => {
        const link = api.link();
        if (link) return call("link", { href: link.href });
        shown.current = text.current;
        call("goto_line", { line: lineAtTop(heads(), api.scrollTop()) });
      },
    },
    { key: "enter", desc: "jump", priority: 4, run: () => {} },
    { key: "s", desc: sync ? "unsync" : "sync", priority: 3, run: () => setSync(!syncOn.current) },
    { key: "e", desc: "source", priority: 5, run: () => call("focus_source", {}) },
  ];
  if (args.test) {
    const t = args.test;
    keys.push(
      { key: "E", desc: "", hidden: true, run: () => app.bus.fire("content", { text: t.after ?? "" }) },
      { key: "F", desc: "", hidden: true, run: () => app.bus.fire("heading", { line: t.line ?? 1 }) },
    );
  }

  return (
    <AppWindow legend={legend}>
      {(inner) => (
        <MdView
          content={content}
          title="preview"
          legend={false}
          truecolor={app.theme.truecolor}
          header={false}
          size={inner}
          keys={keys}
          onQuit={() => app.close("quit")}
          onLink={(l) => call("link", { href: l.href })}
          onLegend={(items) => setLegend(oneEnter(items))}
        />
      )}
    </AppWindow>
  );
}

export default function main(args: PreviewArgs) {
  return <Preview args={args} />;
}
