"use client";

import { useEffect, useRef, useState } from "react";
import { LANGUAGES } from "@/lib/types";

const LS_KEY = "whkb_lang";

export default function LanguageSwitcher() {
  const [lang, setLang] = useState("en");
  const [busy, setBusy] = useState(false);
  const [open, setOpen] = useState(false);
  const [query, setQuery] = useState("");
  const originals = useRef(new Map<Text, string>());
  const observer = useRef<MutationObserver | null>(null);
  const boxRef = useRef<HTMLDivElement | null>(null);

  // --- translation engine ----------------------------------------------------
  function collectTextNodes(): Text[] {
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT, {
      acceptNode(node) {
        const t = node.nodeValue || "";
        if (!t.trim() || t.trim().length < 2) return NodeFilter.FILTER_REJECT;
        const p = node.parentElement;
        if (!p) return NodeFilter.FILTER_REJECT;
        const tag = p.tagName;
        if (tag === "SCRIPT" || tag === "STYLE" || tag === "NOSCRIPT" || tag === "OPTION") return NodeFilter.FILTER_REJECT;
        if (p.closest("[data-no-translate]")) return NodeFilter.FILTER_REJECT;
        if (/^[\s\d.,%→·•|/–—-]+$/.test(t)) return NodeFilter.FILTER_REJECT;
        return NodeFilter.FILTER_ACCEPT;
      },
    });
    const nodes: Text[] = [];
    let n: Node | null;
    while ((n = walker.nextNode())) nodes.push(n as Text);
    return nodes;
  }
  const cacheFor = (c: string): Record<string, string> => {
    try { return JSON.parse(localStorage.getItem(`whkb_tr_${c}`) || "{}"); } catch { return {}; }
  };
  const saveCache = (c: string, v: Record<string, string>) => {
    try { localStorage.setItem(`whkb_tr_${c}`, JSON.stringify(v)); } catch {}
  };

  async function translateTo(code: string) {
    if (code === "en") return restore();
    setBusy(true);
    const nodes = collectTextNodes();
    for (const node of nodes) if (!originals.current.has(node)) originals.current.set(node, node.nodeValue || "");
    const cache = cacheFor(code);
    const sources = Array.from(new Set(nodes.map((n) => (originals.current.get(n) || "").trim()).filter(Boolean)));
    const missing = sources.filter((s) => !(s in cache));
    for (let i = 0; i < missing.length; i += 60) {
      const batch = missing.slice(i, i + 60);
      try {
        const res = await fetch("/api/translate", {
          method: "POST",
          headers: { "content-type": "application/json" },
          body: JSON.stringify({ texts: batch, target: code }),
        });
        const { translations } = await res.json();
        batch.forEach((src, j) => (cache[src] = translations?.[j] ?? src));
      } catch {
        batch.forEach((src) => (cache[src] = src));
      }
    }
    saveCache(code, cache);
    for (const node of nodes) {
      const orig = originals.current.get(node) || "";
      const key = orig.trim();
      if (key && key in cache) node.nodeValue = orig.replace(key, cache[key]);
    }
    setBusy(false);
  }
  function restore() {
    originals.current.forEach((v, node) => { try { node.nodeValue = v; } catch {} });
  }
  function attachObserver(code: string) {
    observer.current?.disconnect();
    if (code === "en") return;
    let timer: any;
    observer.current = new MutationObserver(() => {
      clearTimeout(timer);
      timer = setTimeout(() => translateTo(code), 350);
    });
    observer.current.observe(document.body, { childList: true, subtree: true });
  }

  // --- lifecycle -------------------------------------------------------------
  useEffect(() => {
    const saved = localStorage.getItem(LS_KEY) || "en";
    if (saved !== "en") {
      setLang(saved);
      translateTo(saved).then(() => attachObserver(saved));
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  useEffect(() => {
    function onDoc(e: MouseEvent) {
      if (boxRef.current && !boxRef.current.contains(e.target as Node)) setOpen(false);
    }
    document.addEventListener("mousedown", onDoc);
    return () => document.removeEventListener("mousedown", onDoc);
  }, []);

  function pick(code: string) {
    setLang(code);
    setOpen(false);
    setQuery("");
    localStorage.setItem(LS_KEY, code);
    if (code === "en") { observer.current?.disconnect(); restore(); }
    else translateTo(code).then(() => attachObserver(code));
  }

  const current = LANGUAGES.find((l) => l.code === lang);
  const filtered = query
    ? LANGUAGES.filter((l) => (l.name + l.native + l.code).toLowerCase().includes(query.toLowerCase()))
    : LANGUAGES;

  return (
    <div className="relative" data-no-translate ref={boxRef}>
      <button
        onClick={() => setOpen((o) => !o)}
        aria-label="Language"
        title={`Language: ${current?.name || "English"}`}
        className="inline-flex items-center gap-1 rounded-lg px-2 py-1.5 text-sm text-muted hover:text-ink hover:bg-line/50 transition-colors"
      >
        <span className="text-[15px] leading-none">{busy ? "⏳" : "🌐"}</span>
        <span className="text-[11px] font-medium uppercase tracking-wide">{lang}</span>
      </button>

      {open && (
        <div className="absolute right-0 mt-1.5 w-56 rounded-xl border border-line bg-surface shadow-card overflow-hidden z-50">
          <div className="p-2 border-b border-line">
            <input
              autoFocus
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              placeholder="Search language…"
              className="w-full rounded-lg border border-line bg-canvas px-2.5 py-1.5 text-sm outline-none focus:border-plum-400"
            />
          </div>
          <ul className="max-h-72 overflow-auto py-1">
            {filtered.map((l) => (
              <li key={l.code}>
                <button
                  onClick={() => pick(l.code)}
                  className={`flex w-full items-center justify-between gap-2 px-3 py-1.5 text-left text-sm hover:bg-plum-50 ${
                    l.code === lang ? "text-plum-700 font-medium" : "text-ink"
                  }`}
                >
                  <span className="truncate">{l.native}</span>
                  <span className="shrink-0 text-[10px] uppercase tracking-wide text-muted">{l.code}</span>
                </button>
              </li>
            ))}
            {filtered.length === 0 && <li className="px-3 py-2 text-sm text-muted">No match</li>}
          </ul>
        </div>
      )}
    </div>
  );
}
