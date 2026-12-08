// The live markdown preview as an OpenTUI app (`ui.app`): the core's MdView in a float, fed by
// Lua over events. Lua owns the buffer; this file owns what is on screen.
//
// Events from Lua (`h:emit`):
//   content { text, line?, reset? }  the buffer's text changed: show it, keeping the view on the same heading
//                            (or, when the source cursor (line) is now under another heading, on that one);
//                            `reset`: a different document (the source window got another file): start at its top
//   heading { line }     the source cursor moved to this 1-based line: show the heading it is under
// Handlers in Lua (`app.call`):
//   goto_line { line }   ⏎: the source window goes to this line (the heading at the top of the view)
//   focus_source {}      e: the cursor goes back to the source window
//   link { href }        ⏎ on a chosen link: a web link opens in the browser, a file in the source window
//
// Standalone (`opentui-nvim app opentui/preview.tsx --args-file=…`) every call rejects; the frame tests
// play the events with the script's `emit` step: { "emit": "heading", "payload": { "line": 12 } }.
//
// The page is read and moved through the core's MdView api (`viewRef`: headings(), scrollTo(),
// scrollToHeading()); `pager.ts` falls back to the renderer tree on a core that has none.
import { useRenderer } from "@opentui/react";
import { AppWindow, useApp, useAppEvent } from "opentui-nvim/app";
import type { PriorityItem } from "opentui-nvim/legend";
import { type MdKey, MdView, type MdViewApi } from "opentui-nvim/mdview";
import { useLayoutEffect, useMemo, useRef, useState } from "react";
import { type Anchor, anchorOf, type Head, indexAtLine, join, type Key, keyAtLine, legendFor, lineAtTop, sameKey, scan, scrollFor } from "./model.ts";
import { pagerFor } from "./pager.ts";

export interface PreviewArgs {
  md: string;
  /** Follow the source cursor with the view (`s` toggles). Default true. */
  sync?: boolean;
  /** The key in the source that moves the keyboard here; the app lists it while it has no keyboard. */
  focus_key?: string;
}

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
  /** The text React has handed to the view: only after this is `next`, the view's rows are the new page's. */
  const committed = useRef(content);
  useLayoutEffect(() => {
    committed.current = content;
  }, [content]);
  const syncOn = useRef(sync);
  syncOn.current = sync;
  const shown = useRef("");
  /** The heading the view last followed to, so an edit can tell "typed a new heading" from "typed in this one". */
  const followed = useRef<Key | undefined>(undefined);
  const viewRef = useRef<MdViewApi | null>(null);
  const pager = useMemo(() => pagerFor(() => viewRef.current, () => renderer.root), [renderer]);

  /** The page's headings with the rows they are drawn on (empty while the renderer and the source disagree). */
  const heads = (): Head[] => {
    const sources = scan(shown.current);
    return join(sources, pager.rows(sources.length));
  };

  /**
   * Run `apply` after the next frames, because rows are known only once a frame has laid the page out
   * (a post-process hook, not a timer: a test renderer has no clock). `apply` says whether it is done;
   * a first try runs at once (the view may be drawn already); `all` skips it and keeps applying for every one of the 6 frames, so the page settles where it should.
   */
  const settle = (apply: () => boolean, all = false) => {
    if (!all && apply()) return;
    let frames = 0;
    const look = () => {
      const done = apply();
      if ((done && !all) || ++frames >= 6) queueMicrotask(() => renderer.removePostProcessFn(look));
    };
    renderer.addPostProcessFn(look);
    renderer.requestRender();
  };

  /** Keep the view on the heading it was on once the new text is drawn, or go to the heading just typed under the cursor. */
  const restore = (a: Anchor, next: string, line: number | undefined) => {
    const sources = scan(next);
    const key = line !== undefined && syncOn.current ? keyAtLine(sources, line) : undefined;
    const typed = key && !sameKey(key, followed.current) ? indexAtLine(sources, line as number) : -1;
    if (typed >= 0) followed.current = key;
    settle(() => {
      if (text.current !== next) return true;
      if (committed.current !== next) return false;
      shown.current = next;
      const h = heads();
      if (h.length === 0) return false;
      if (typed >= 0) pager.scrollToHeading(typed, sources.length);
      else pager.scrollTo(scrollFor(a, h, Number.MAX_SAFE_INTEGER));
      return true;
    }, true);
  };

  const show = (next: string, line: number | undefined, reset = false) => {
    if (next === text.current && !reset) return;
    const a = reset ? { heading: -1, title: "", nth: 0, below: 0 } : anchorOf(heads(), pager.top());
    if (reset) followed.current = undefined;
    text.current = next;
    setContent(next);
    restore(a, next, line);
  };
  const follow = (line: number) => {
    if (!syncOn.current) return;
    shown.current = text.current;
    const sources = scan(shown.current);
    const at = indexAtLine(sources, line);
    followed.current = keyAtLine(sources, line);
    settle(() => {
      if (sources.length > 0 && heads().length === 0) return false;
      if (at < 0) pager.scrollTo(0);
      else pager.scrollToHeading(at, sources.length);
      return true;
    });
  };

  useAppEvent<{ text: string; line?: number; reset?: boolean }>("content", (p) =>
    show(String(p.text), p.line === undefined ? undefined : Number(p.line), p.reset === true),
  );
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
        call("goto_line", { line: lineAtTop(heads(), pager.top()) });
      },
    },
    { key: "enter", desc: "jump", priority: 2, run: () => {} },
    { key: "s", desc: sync ? "unsync" : "sync", priority: 3, run: () => setSync(!syncOn.current) },
    { key: "e", desc: "source", priority: 1, run: () => call("focus_source", {}) },
  ];
  return (
    <AppWindow legend={legendFor(app.focused, legend, args.focus_key)}>
      {(inner) => (
        <MdView
          content={content}
          title="preview"
          legend={false}
          truecolor={app.theme.truecolor}
          header={false}
          size={inner}
          keys={keys}
          viewRef={viewRef}
          active={app.focused}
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
