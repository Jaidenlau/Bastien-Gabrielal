"use client";

import { useState, useRef, useEffect, useCallback } from "react";
import { usePathname } from "next/navigation";
import { MARKETS, Market } from "@/lib/types";

interface Msg { role: "user" | "assistant"; text: string; sources?: any[] }
interface SessionRow { id: string; title: string | null; updated_at: string }

const SUGGESTIONS = [
  "How does postpartum recovery differ between the US and China?",
  "What are the warning signs after birth?",
  "When is folic acid recommended?",
];

function fmtDate(s: string) {
  try { return new Date(s).toLocaleDateString(undefined, { month: "short", day: "numeric" }); } catch { return ""; }
}

export default function ChatWidget() {
  const pathname = usePathname();
  const [open, setOpen] = useState(false);
  const [big, setBig] = useState(false);
  const [messages, setMessages] = useState<Msg[]>([]);
  const [input, setInput] = useState("");
  const [markets, setMarkets] = useState<Market[]>([]);
  const [loading, setLoading] = useState(false);
  const [authed, setAuthed] = useState<boolean>(false);
  const [sessions, setSessions] = useState<SessionRow[]>([]);
  const [sessionId, setSessionId] = useState<string | null>(null);
  const [view, setView] = useState<"chat" | "history">("chat");
  const scroller = useRef<HTMLDivElement | null>(null);
  const sendRef = useRef<(t: string) => void>(() => {});

  useEffect(() => {
    scroller.current?.scrollTo({ top: scroller.current.scrollHeight, behavior: "smooth" });
  }, [messages, loading]);

  // Load auth state + saved conversations. Called on open and after each turn.
  const refreshHistory = useCallback(async () => {
    try {
      const r = await fetch("/api/chat/history");
      const d = await r.json();
      setAuthed(!!d.authed);
      setSessions(Array.isArray(d.sessions) ? d.sessions : []);
    } catch { /* stays anonymous */ }
  }, []);

  useEffect(() => { if (open) refreshHistory(); }, [open, refreshHistory]);

  // Search boxes dispatch `whkb:ask` — open the assistant and answer here.
  useEffect(() => {
    const onAsk = (e: Event) => {
      const query = (e as CustomEvent).detail?.q as string | undefined;
      setOpen(true);
      setView("chat");
      if (query) sendRef.current(query);
    };
    window.addEventListener("whkb:ask", onAsk);
    return () => window.removeEventListener("whkb:ask", onAsk);
  }, []);

  if (pathname?.startsWith("/login")) return null;

  async function send(text: string) {
    if (!text.trim() || loading) return;
    setView("chat");
    setMessages((m) => [...m, { role: "user", text }]);
    setInput("");
    setLoading(true);
    try {
      const r = await fetch("/api/chat", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ query: text, markets, sessionId }),
      });
      const data = await r.json();
      setMessages((m) => [...m, { role: "assistant", text: data.answer, sources: data.sources }]);
      if (data.sessionId) { setSessionId(data.sessionId); refreshHistory(); }
    } catch {
      setMessages((m) => [...m, { role: "assistant", text: "Something went wrong reaching the knowledge base." }]);
    } finally {
      setLoading(false);
    }
  }
  sendRef.current = send;

  async function openSession(id: string) {
    setView("chat");
    setLoading(true);
    try {
      const r = await fetch(`/api/chat/history?id=${id}`);
      const d = await r.json();
      const msgs: Msg[] = (d.messages || []).map((m: any) => ({ role: m.role, text: m.content, sources: m.sources }));
      setMessages(msgs);
      setSessionId(id);
    } catch { /* ignore */ } finally { setLoading(false); }
  }

  function newChat() {
    setMessages([]);
    setSessionId(null);
    setView("chat");
  }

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
            <div className="flex items-center gap-2 min-w-0">
              <span className="grid h-7 w-7 shrink-0 place-items-center rounded-lg bg-white/20 font-serif">V</span>
              <div className="leading-tight min-w-0">
                <div className="text-sm font-semibold truncate">Ask the knowledge base</div>
                <div className="text-[10px] text-white/80 truncate">Answers only from verified sources</div>
              </div>
            </div>
            <div className="flex items-center gap-0.5">
              {authed && (
                <>
                  <button onClick={newChat} title="New chat" aria-label="New chat" className="rounded-md px-1.5 py-1 hover:bg-white/15">
                    <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round"><path d="M12 5v14M5 12h14" /></svg>
                  </button>
                  <button onClick={() => setView(view === "history" ? "chat" : "history")} title="History" aria-label="History"
                    className={`rounded-md px-1.5 py-1 hover:bg-white/15 ${view === "history" ? "bg-white/20" : ""}`}>
                    <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="12" r="9" /><path d="M12 7v5l3 2" /></svg>
                  </button>
                </>
              )}
              <button onClick={() => setBig(!big)} title={big ? "Shrink" : "Expand"} aria-label="Resize" className="rounded-md px-1.5 py-1 hover:bg-white/15">
                {big ? "⤡" : "⤢"}
              </button>
              <button onClick={() => setOpen(false)} title="Close" aria-label="Close" className="rounded-md px-2 py-1 hover:bg-white/15">✕</button>
            </div>
          </div>

          {/* HISTORY VIEW */}
          {view === "history" ? (
            <div className="flex-1 overflow-y-auto px-3 py-3 bg-canvas">
              <div className="mb-2 flex items-center justify-between">
                <p className="text-xs font-semibold uppercase tracking-wide text-muted">Your conversations</p>
                <button onClick={newChat} className="text-xs font-medium text-plum-700 hover:underline">+ New chat</button>
              </div>
              {sessions.length === 0 ? (
                <p className="text-sm text-muted mt-4">No saved chats yet. Ask something and it&apos;ll appear here.</p>
              ) : (
                <div className="space-y-1.5">
                  {sessions.map((s) => (
                    <button key={s.id} onClick={() => openSession(s.id)}
                      className={`flex w-full items-center justify-between gap-2 rounded-xl border px-3 py-2.5 text-left transition-colors ${
                        s.id === sessionId ? "border-plum-400 bg-plum-50" : "border-line bg-surface hover:border-plum-300"
                      }`}>
                      <span className="min-w-0 truncate text-sm text-ink">{s.title || "Untitled chat"}</span>
                      <span className="shrink-0 text-[10px] text-muted">{fmtDate(s.updated_at)}</span>
                    </button>
                  ))}
                </div>
              )}
            </div>
          ) : (
            /* CHAT VIEW */
            <div ref={scroller} className="flex-1 overflow-y-auto px-3 py-3 bg-canvas">
              {messages.length === 0 && (
                <div className="mt-2">
                  <p className="text-sm text-muted mb-2">Ask about any stage, market or claim.</p>
                  <div className="flex flex-col gap-1.5">
                    {SUGGESTIONS.map((s) => (
                      <button key={s} onClick={() => send(s)} className="chip text-left text-xs py-1.5">{s}</button>
                    ))}
                  </div>
                  {!authed && (
                    <p className="mt-4 rounded-lg bg-plum-50 px-3 py-2 text-[11px] text-plum-700">
                      <a href="/login" className="font-medium underline">Log in</a> to save your chats and revisit them later.
                    </p>
                  )}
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
                          <div className="mt-2 border-t border-line pt-2 text-[11px] text-muted space-y-0.5">
                            {m.sources.map((s: any, j: number) => (
                              <a key={j} href={`/claim/${s.id}`} className="block hover:text-plum-700">
                                <span className="text-ink">{s.market}</span> · {s.evidence_level?.replace("_", " ")} · {s.sources?.map((x: any) => x.publisher).join(", ")}
                              </a>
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
          )}

          {/* market filter + input */}
          {view === "chat" && (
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
                <button type="submit" disabled={loading} className="btn-primary px-3 py-2 text-sm" aria-label="Send">↑</button>
              </form>
              <p className="mt-1.5 text-center text-[10px] text-muted">
                Answers only from verified sources · not medical advice
              </p>
            </div>
          )}
        </div>
      )}

      {/* launcher */}
      <button
        onClick={() => setOpen(!open)}
        aria-label={open ? "Close assistant" : "Open assistant"}
        className="ml-auto flex items-center gap-2 rounded-full bg-plum-600 text-white pl-4 pr-5 py-3 shadow-card hover:bg-plum-700 transition-colors"
      >
        <span className="text-lg leading-none">{open ? "✕" : "💬"}</span>
        {!open && <span className="text-sm font-medium">Ask</span>}
      </button>
    </div>
  );
}
