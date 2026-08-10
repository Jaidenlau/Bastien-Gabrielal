"use client";
import { useState } from "react";

// The search box is an entry point to the chatbot — the one place you "ask" the
// verified knowledge base. Submitting opens the floating assistant with the
// question already sent, so there is no separate keyword-search surface to learn.
export default function SearchBar({ initial = "", autoFocus = false }: { initial?: string; autoFocus?: boolean }) {
  const [q, setQ] = useState(initial);
  return (
    <form
      onSubmit={(e) => {
        e.preventDefault();
        const text = q.trim();
        if (!text) return;
        window.dispatchEvent(new CustomEvent("whkb:ask", { detail: { q: text } }));
        setQ("");
      }}
      className="relative"
    >
      <span className="pointer-events-none absolute left-4 top-1/2 -translate-y-1/2 text-muted">⌕</span>
      <input
        value={q}
        onChange={(e) => setQ(e.target.value)}
        autoFocus={autoFocus}
        placeholder="Ask the verified knowledge base a question…"
        className="w-full rounded-xl border border-line bg-surface pl-10 pr-4 py-3 text-[15px] outline-none focus:border-plum-400"
      />
    </form>
  );
}
