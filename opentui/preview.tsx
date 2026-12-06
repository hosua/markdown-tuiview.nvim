// The live markdown preview as an OpenTUI app (`ui.app`): the core's MdView in a float, fed by
// Lua over events. Lua owns the buffer; this file owns what is on screen.
//
// Events from Lua (`h:emit`):
//   content { text, line? }  the buffer's text changed: show it, keeping the view on the same heading
//                            (or, when the source cursor (line) is now under another heading, on that one)
//   heading { line }     the source cursor moved to this 1-based line: show the heading it is under
// Handlers in Lua (`app.call`):
//   goto_line { line }   ⏎: the source window goes to this line (the heading at the top of the view)
//   focus_source {}      e: the cursor goes back to the source window
//   link { href }        ⏎ on a chosen link: a web link opens in the browser, a file in the source window
//
// Standalone (`opentui-nvim app opentui/preview.tsx --args-file=…`) every call rejects and no
// event comes, so the frame tests pass `args.test`: `E` shows `test.after` as an edit and `F`
// moves the source cursor to `test.line`, `D` shows `test.after` with the cursor on `test.edit_line`.
// The keys exist only when `args.test` does.
import { useRenderer } from "@opentui/react";
import { AppWindow, useApp, useAppEvent } from "opentui-nvim/app";
import type { PriorityItem } from "opentui-nvim/legend";
import { type MdKey, MdView } from "opentui-nvim/mdview";
import { useRef, useState } from "react";
import { type Anchor, anchorOf, type Head, join, type Key, keyAtLine, lineAtTop, rowForLine, sameKey, scan, scrollFor } from "./model.ts";

export interface PreviewArgs {
  md: string;
  /** Follow the source cursor with the view (`s` toggles). Default true. */
  sync?: boolean;
  test?: { after?: string; line?: number; edit_line?: number };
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
  /** The heading the view last followed to, so an edit can tell "typed a new heading" from "typed in this one". */
  const followed = useRef<Key | undefined>(undefined);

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
  const restore = (a: Anchor, next: string, line: number | undefined) => {
    let frames = 0;
    const prev = followed.current;
    const done = () => queueMicrotask(() => renderer.removePostProcessFn(look));
    const look = () => {
      if (text.current !== next) return done();
      const md = find(renderer.root, isMarkdown);
      const b = box();
      shown.current = next;
      const h = md && md.content === next ? heads() : [];
      if (b && h.length > 0) {
        const key = line !== undefined && syncOn.current ? keyAtLine(h, line) : undefined;
        if (key && !sameKey(key, prev)) {
          // the cursor is under a heading the view has not been at (a new one, typed): go there
          followed.current = key;
          b.scrollTo(Math.max(0, Math.min(rowForLine(h, line as number), max(b))));
        } else {
          const row = scrollFor(a, h, max(b));
          if (row !== b.scrollTop) b.scrollTo(row);
        }
      }
      if (++frames >= 6) done();
    };
    renderer.addPostProcessFn(look);
    renderer.requestRender();
  };

  const show = (next: string, line: number | undefined) => {
    const b = box();
    if (next === text.current) return;
    const a = anchorOf(heads(), b?.scrollTop ?? 0);
    text.current = next;
    setContent(next);
    restore(a, next, line);
  };
  const follow = (line: number) => {
    if (!syncOn.current) return;
    shown.current = text.current;
    const h = heads();
    followed.current = keyAtLine(h, line);
    scrollToRow(rowForLine(h, line));
  };

  useAppEvent<{ text: string; line?: number }>("content", (p) => show(String(p.text), p.line === undefined ? undefined : Number(p.line)));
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
    { key: "enter", desc: "jump", priority: 2, run: () => {} },
    { key: "s", desc: sync ? "unsync" : "sync", priority: 3, run: () => setSync(!syncOn.current) },
    { key: "e", desc: "source", priority: 1, run: () => call("focus_source", {}) },
  ];
  if (args.test) {
    const t = args.test;
    keys.push(
      { key: "E", desc: "", hidden: true, run: () => app.bus.fire("content", { text: t.after ?? "" }) },
      { key: "F", desc: "", hidden: true, run: () => app.bus.fire("heading", { line: t.line ?? 1 }) },
      { key: "D", desc: "", hidden: true, run: () => app.bus.fire("content", { text: t.after ?? "", line: t.edit_line }) },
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
