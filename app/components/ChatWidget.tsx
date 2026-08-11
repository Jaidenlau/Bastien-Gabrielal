"use client";

import { useState, useRef, useEffect } from "react";
import { usePathname } from "next/navigation";
import { MARKETS, Market } from "@/lib/types";

interface Msg { role: "user" | "assistant"; text: string; sources?: any[] }

const SUGGESTIONS = [
  "How does postpartum recovery differ between the US and China?",
  "What are the warning signs after birth?",
  "When is folic acid recommended?",
];

export default function ChatWidget() {
  const pathname = usePathname();
  const [open, setOpen] = useState(false);
  const [big, setBig] = useState(false);
  const [messages, setMessages] = useState<Msg[]>([]);
  const [input, setInput] = useState("");
  const [markets, setMarkets] = useState<Market[]>([]);
  const [loading, setLoading] = useState(false);
  const scroller = useRef<HTMLDivElement | null>(null);
  const sendRef = useRef<(t: string) => void>(() => {});

  useEffect(() => {
    scroller.current?.scrollTo({ top: scroller.current.scrollHeight, behavior: "smooth" });
  }, [messages, loading]);

  // The search boxes across the app dispatch `whkb:ask` — open the assistant and
  // answer the question here, so "search" and "ask" are the same single surface.
  useEffect(() => {
    const onAsk = (e: Event) => {
      const q = (e as CustomEvent).detail?.q as string | undefined;
      setOpen(true);
      if (q) sendRef.current(q);
    };
    window.addEventListener("whkb:ask", onAsk);
    return () => window.removeEventListener("whkb:ask", onAsk);
  }, []);

  if (pathname?.startsWith("/login")) return null;

  async function send(text: string) {
    if (!text.trim() || loading) return;
    setMessages((m) => [...m, { role: "user", text }]);
    setInput("");
    setLoading(true);
    try {
      const r = await fetch("/api/chat", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ query: text, markets }),
      });
      const data = await r.json();
      setMessages((m) => [...m, { role: "assistant", text: data.answer, sources: data.sources }]);
    } catch {
      setMessages((m) => [...m, { role: "assistant", text: "Something went wrong reaching the knowledge base." }]);
    } finally {
      setLoading(false);
    }
  }
  sendRef.current = send;

  return (
    <div data-no-translate className="fixed bottom-5 right-5 z-40 print:hidden">
      {open && (
        <div
          className={`mb-3 flex flex-col overflow-hidden rounded-2xl border border-line bg-surface shadow-card ${
            big ? "h-[80vh] w-[min(92vw,560px)]" : "h-[70vh] w-[min(92vw,380px)]"
          }`}
        >
          {/* header */}
          <div className="flex items-center justify-between gap-2 bg-gradient-to-r from-plum-600 to-plum-700 px-4 py-3 text-white">
            <div className="flex items-center gap-2">
              <span className="grid h-7 w-7 place-items-center rounded-lg bg-white/20 font-serif">V</span>
              <div className="leading-tight">
                <div className="text-sm font-semibold">Ask the knowledge base</div>
                <div className="text-[10px] text-white/80">Answers only from verified sources</div>
              </div>
            </div>
            <div className="flex items-center gap-1">
              <button onClick={() => setBig(!big)} title={big ? "Shrink" : "Expand"} className="rounded-md px-1.5 py-1 hover:bg-white/15">
                {big ? "⤡" : "⤢"}
              </button>
              <button onClick={() => setOpen(false)} title="Close" className="rounded-md px-2 py-1 hover:bg-white/15">✕</button>
            </div>
          </div>

          {/* messages */}
          <div ref={scroller} className="flex-1 overflow-y-auto px-3 py-3 bg-canvas">
            {messages.length === 0 && (
              <div className="mt-2">
                <p className="text-sm text-muted mb-2">Ask about any stage, market or claim.</p>
                <div className="flex flex-col gap-1.5">
                  {SUGGESTIONS.map((s) => (
                    <button key={s} onClick={() => send(s)} className="chip text-left text-xs py-1.5">{s}</button>
                  ))}
                </div>
              </div>
            )}
            <div className="space-y-3">
              {messages.map((m, i) => (
                <div key={i} className={m.role === "user" ? "flex justify-end" : ""}>
                  {m.role === "user" ? (
                    <div className="rounded-2xl bg-plum-600 text-white px-3.5 py-2 max-w-[85%] text-sm">{m.text}</div>
                  ) : (
                    <div className="rounded-2xl bg-surface border border-line px-3.5 py-2.5 max-w-[92%] text-sm">
                      <div className="whitespace-pre-wrap leading-relaxed">{m.text}</div>
                      {m.sources && m.sources.length > 0 && (
                        <div className="mt-2 border-t border-line pt-2 text-[11px] text-muted">
                          {m.sources.map((s: any, j: number) => (
                            <div key={j}>
                              <span className="text-ink">{s.market}</span> · {s.evidence_level?.replace("_", " ")} · {s.sources?.map((x: any) => x.publisher).join(", ")}
                            </div>
                          ))}
                        </div>
                      )}
                    </div>
                  )}
                </div>
              ))}
              {loading && <div className="text-xs text-muted animate-pulse">Searching the knowledge base…</div>}
            </div>
          </div>

          {/* market filter + input */}
          <div className="border-t border-line px-3 py-2.5 bg-surface">
            <div className="flex flex-wrap items-center gap-1 mb-2">
              {MARKETS.map((m) => (
                <button
                  key={m.code}
                  onClick={() => setMarkets((s) => (s.includes(m.code) ? s.filter((x) => x !== m.code) : [...s, m.code]))}
                  className={`chip py-0.5 px-2 text-[11px] ${markets.includes(m.code) ? "chip-active" : ""}`}
                >
                  {m.flag} {m.code}
                </button>
              ))}
            </div>
            <form onSubmit={(e) => { e.preventDefault(); send(input); }} className="flex items-center gap-2">
              <input
                value={input}
                onChange={(e) => setInput(e.target.value)}
                placeholder="Ask a question…"
                className="flex-1 rounded-xl border border-line bg-canvas px-3 py-2 text-sm outline-none focus:border-plum-400"
              />
              <button type="submit" disabled={loading} className="btn-primary px-3 py-2 text-sm">↑</button>
            </form>
            <p className="mt-1.5 text-center text-[10px] text-muted">
              Answers only from verified sources · not medical advice
            </p>
          </div>
        </div>
      )}

      {/* launcher */}
      <button
        onClick={() => setOpen(!open)}
        className="ml-auto flex items-center gap-2 rounded-full bg-plum-600 text-white pl-4 pr-5 py-3 shadow-card hover:bg-plum-700 transition-colors"
      >
        <span className="text-lg leading-none">{open ? "✕" : "💬"}</span>
        {!open && <span className="text-sm font-medium">Ask</span>}
      </button>
    </div>
  );
}
