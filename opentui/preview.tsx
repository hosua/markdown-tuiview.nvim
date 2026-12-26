// The markdown preview as an OpenTUI app (`ui.app`): the core's MdReader in a float. Lua owns the
// buffer; this file owns what is on screen.
//
// Events from Lua (`h:emit`):
//   content { text, line?, page? }  the buffer's text changed: show it and stay where the reader is (or go to
//                        the heading typed at the source cursor, `line`). With `page` it is another document.
//   heading { line }     the source cursor moved to this 1-based line: show the heading it is under
// Handlers in Lua (`app.call`):
//   place { doc, place } where the reader is, so the next preview of `doc` opens there
//   link { href }        ⏎ on a link that leaves the page. Answers { anchor } when it is a heading of this one
//   back {}              C-o after a link opened this page: the page before it
//   focus_source {}      s in a side window: the cursor goes back to the source
//
// Standalone (`opentui-nvim app opentui/preview.tsx --args-file=…`) every call rejects; the frame tests
// play the events with the script's `emit` step: { "emit": "heading", "payload": { "line": 12 } }.
import { AppWindow, useApp, useAppEvent } from "opentui-nvim/app";
import type { PriorityItem } from "opentui-nvim/legend";
import { MdReader, type MdReaderApi, type ReaderPlace, type ReaderStart } from "opentui-nvim/mdreader";
import { useEffect, useRef, useState } from "react";
import { indexAtLine, type Key, keyAtLine, legendFor, sameKey, scan } from "./model.ts";

/** A document: what Lua calls it, and where to open it. */
interface Page {
  doc: string;
  place?: ReaderPlace;
  anchor?: string;
  /** The source cursor's line: open at its heading. */
  line?: number;
  /** A link led here: C-o goes back. */
  back?: boolean;
}

export interface PreviewArgs {
  md: string;
  page?: Page;
  /** Go to the heading typed at the source cursor. Default true. */
  sync?: boolean;
  /** The key in the source that moves the keyboard here; the app lists it while it has no keyboard. */
  focus_key?: string;
  /** A window beside the source (not modal): `s` goes back to the source. */
  side?: boolean;
}

/** Quiet time before a new place is reported to Lua. */
const PLACE_MS = 200;

function startOf(p: Page | undefined, text: string): ReaderStart {
  if (p?.anchor) return { anchor: p.anchor };
  if (p?.place) return { place: p.place };
  return { heading: p?.line ? indexAtLine(scan(text), p.line) : -1 };
}

function Preview({ args }: { args: PreviewArgs }) {
  const app = useApp();
  const [shown, setShown] = useState(() => ({ id: 0, text: args.md, page: args.page, start: startOf(args.page, args.md) }));
  const now = useRef(shown);
  const [legend, setLegend] = useState<PriorityItem[]>([]);
  const view = useRef<MdReaderApi | null>(null);
  /** The heading the source cursor was last under: an edit follows only when it changed. */
  const followed = useRef<Key | undefined>(undefined);

  const problem = (e: Error) => view.current?.note(e.message);
  const call = (handler: string, payload: object) => app.call<{ error?: string; anchor?: string }>(handler, payload);

  // ---- the place goes to Lua when the reader rests, and before anything takes the page away
  const pending = useRef<{ timer: ReturnType<typeof setTimeout>; send: () => Promise<unknown> } | null>(null);
  const flush = async () => {
    const p = pending.current;
    if (!p) return;
    clearTimeout(p.timer);
    pending.current = null;
    await p.send().catch(() => {});
  };
  const moved = (place: ReaderPlace) => {
    const doc = now.current.page?.doc;
    if (!doc) return;
    if (pending.current) clearTimeout(pending.current.timer);
    pending.current = { timer: setTimeout(() => void flush(), PLACE_MS), send: () => call("place", { doc, place }) };
  };
  useEffect(
    () => () => {
      if (pending.current) clearTimeout(pending.current.timer);
    },
    [],
  );

  const show = (text: string, page?: Page) => {
    const old = now.current;
    now.current = page ? { id: old.id + 1, text, page, start: startOf(page, text) } : { ...old, text };
    setShown(now.current);
  };
  useAppEvent<{ text: string; line?: number; page?: Page }>("content", (p) => {
    const text = String(p.text);
    if (p.page) {
      followed.current = undefined;
      show(text, p.page);
      return;
    }
    show(text);
    if (p.line === undefined || args.sync === false) return;
    const heads = scan(text);
    const key = keyAtLine(heads, Number(p.line));
    if (!key || sameKey(key, followed.current)) return;
    followed.current = key;
    const at = indexAtLine(heads, Number(p.line));
    // the reader has the new text after this render
    setTimeout(() => view.current?.toHeading(at), 0);
  });
  useAppEvent<{ line: number }>("heading", (p) => {
    const heads = scan(now.current.text);
    followed.current = keyAtLine(heads, Number(p.line));
    view.current?.toHeading(indexAtLine(heads, Number(p.line)));
  });

  const link = async (href: string) => {
    await flush();
    const r = await call("link", { href });
    if (r?.error) view.current?.note(r.error);
    else if (r?.anchor) view.current?.toAnchor(r.anchor);
  };
  const back = async () => {
    await flush();
    const r = await call("back", {});
    if (r?.error) view.current?.note(r.error);
  };
  return (
    <AppWindow legend={legendFor(app.focused, legend, args.focus_key)}>
      {(inner) => (
        <MdReader
          content={shown.text}
          id={String(shown.id)}
          start={shown.start}
          size={inner}
          active={app.focused}
          viewRef={view}
          keys={args.side ? [{ key: "s", desc: "source", run: () => void call("focus_source", {}).catch(problem) }] : undefined}
          onQuit={() => void flush().then(() => app.close("quit"))}
          onLink={(l) => void link(l.href).catch(problem)}
          onBack={shown.page?.back ? () => void back().catch(problem) : undefined}
          onMove={moved}
          onLegend={setLegend}
        />
      )}
    </AppWindow>
  );
}

export default function main(args: PreviewArgs) {
  return <Preview args={args} />;
}
