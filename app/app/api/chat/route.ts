import { NextRequest, NextResponse } from "next/server";
import { answer, answerCommunity, parseDataUrl } from "@/lib/rag";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { saveChatTurn } from "@/lib/data";

export const runtime = "nodejs";

// Guard against an oversized attachment (base64 is ~1.37× the bytes). ~7MB of
// base64 ≈ a 5MB image, which the client downscales below anyway.
const MAX_IMAGE_CHARS = 7_000_000;

export async function POST(req: NextRequest) {
  const body = await req.json().catch(() => ({}));
  const { query, markets, sessionId, image } = body as {
    query?: string;
    markets?: Market[];
    sessionId?: string | null;
    image?: string | null;
    mode?: string;
    stage?: string | null;
  };

  const img = typeof image === "string" && image.length <= MAX_IMAGE_CHARS ? parseDataUrl(image) : null;
  const hasQuery = typeof query === "string" && query.trim().length > 0;
  if (!hasQuery && !img) {
    return NextResponse.json({ error: "Missing query" }, { status: 400 });
  }
  const q = hasQuery ? (query as string) : "";
  const mkts = Array.isArray(markets) ? markets : [];
  // "community" mode answers from the forums-&-social layer (still evidence-checked);
  // it has no image path, so an image implies the verified path regardless.
  const VALID_STAGES = new Set([
    "preconception", "pregnancy_t1", "pregnancy_t2", "pregnancy_t3",
    "postpartum_early", "postpartum_months_1_3", "postpartum_months_4_12",
  ]);
  const stage = typeof (body as any).stage === "string" && VALID_STAGES.has((body as any).stage) ? (body as any).stage : undefined;
  const mode = (body as any).mode;
  // "both" answers the same question two ways at once — the verified evidence and
  // the (separately evidence-checked) community conversation — so the user never
  // has to switch modes. Kept as two clearly-labelled blocks, never blended.
  let result: any;
  if (mode === "both" && !img) {
    const [v, c] = await Promise.all([answer(q, mkts, null, { stage }), answerCommunity(q, mkts)]);
    result = { ...v, community: { answer: c.answer, sources: c.sources } };
  } else if (mode === "community" && !img) {
    result = await answerCommunity(q, mkts);
  } else {
    result = await answer(q, mkts, img, { stage });
  }

  // Persist the turn for logged-in users so their history survives.
  let savedSessionId: string | null = null;
  const email = readSession(req.cookies.get(SESSION_COOKIE)?.value);
  if (email) {
    const stored = q || (img ? "📷 Image" : "");
    savedSessionId = await saveChatTurn(email, sessionId ?? null, stored, result.answer, result.sources);
  }
  return NextResponse.json({ ...result, sessionId: savedSessionId });
}

type Market = "US" | "EU" | "CN" | "AU";
