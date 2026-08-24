"use client";
import React from "react";

// Renders assistant text as clean prose — no raw markdown symbols on screen.
// Handles **bold**, *italic*, bullet lists, paragraphs, small headings, and turns
// [n] citation markers into little clickable source chips. No external library.

type CiteFn = (n: number) => string | null;

export default function AnswerText({ text, cite }: { text?: string; cite?: CiteFn }) {
  const blocks = toBlocks(text || "");
  return <div className="space-y-2 leading-relaxed">{blocks.map((b, i) => renderBlock(b, i, cite))}</div>;
}

type Block = { type: "p" | "ul" | "h"; lines: string[] };

function toBlocks(text: string): Block[] {
  const lines = text.replace(/\r/g, "").split("\n");
  const blocks: Block[] = [];
  let cur: Block | null = null;
  const flush = () => { if (cur) blocks.push(cur); cur = null; };
  for (const raw of lines) {
    const t = raw.trim();
    if (!t) { flush(); continue; }
    if (/^#{1,6}\s+/.test(t)) { flush(); blocks.push({ type: "h", lines: [t.replace(/^#{1,6}\s+/, "")] }); continue; }
    if (/^[-*•]\s+/.test(t) || /^\d+[.)]\s+/.test(t)) {
      if (!cur || cur.type !== "ul") { flush(); cur = { type: "ul", lines: [] }; }
      cur.lines.push(t.replace(/^[-*•]\s+/, "").replace(/^\d+[.)]\s+/, ""));
    } else {
      if (!cur || cur.type !== "p") { flush(); cur = { type: "p", lines: [] }; }
      cur.lines.push(t);
    }
  }
  flush();
  return blocks;
}

function renderBlock(b: Block, key: number, cite?: CiteFn) {
  if (b.type === "ul") {
    return (
      <ul key={key} className="list-disc space-y-1 pl-4 marker:text-plum-400">
        {b.lines.map((l, i) => <li key={i}>{renderInline(l, cite)}</li>)}
      </ul>
    );
  }
  if (b.type === "h") {
    return <p key={key} className="font-semibold text-ink">{renderInline(b.lines[0], cite)}</p>;
  }
  return <p key={key}>{renderInline(b.lines.join(" "), cite)}</p>;
}

// Inline: **bold**, *italic*, and [n] citation chips.
function renderInline(s: string, cite?: CiteFn): React.ReactNode[] {
  const out: React.ReactNode[] = [];
  const re = /\*\*(.+?)\*\*|\*(?!\s)([^*\n]+?)\*|\[(\d+)\]/g;
  let last = 0;
  let m: RegExpExecArray | null;
  let k = 0;
  while ((m = re.exec(s))) {
    if (m.index > last) out.push(s.slice(last, m.index));
    if (m[1] !== undefined) {
      out.push(<strong key={k++} className="font-semibold text-ink">{m[1]}</strong>);
    } else if (m[2] !== undefined) {
      out.push(<em key={k++}>{m[2]}</em>);
    } else if (m[3] !== undefined) {
      const n = parseInt(m[3], 10);
      const href = cite ? cite(n) : null;
      out.push(
        <sup key={k++} className="ml-0.5 align-super">
          {href ? (
            <a href={href} className="rounded bg-plum-50 px-1 py-px text-[9px] font-semibold text-plum-700 no-underline hover:bg-plum-100">{n}</a>
          ) : (
            <span className="rounded bg-canvas px-1 py-px text-[9px] font-semibold text-muted">{n}</span>
          )}
        </sup>
      );
    }
    last = re.lastIndex;
  }
  if (last < s.length) out.push(s.slice(last));
  return out;
}
