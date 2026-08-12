import { NextRequest, NextResponse } from "next/server";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { listChatSessions, getChatSessionMessages } from "@/lib/data";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

// GET /api/chat/history            -> list the logged-in user's saved conversations
// GET /api/chat/history?id=<uuid>  -> the messages of one conversation
export async function GET(req: NextRequest) {
  const email = readSession(req.cookies.get(SESSION_COOKIE)?.value);
  if (!email) return NextResponse.json({ authed: false, sessions: [] });

  const id = req.nextUrl.searchParams.get("id");
  if (id) {
    const messages = await getChatSessionMessages(email, id);
    if (!messages) return NextResponse.json({ error: "Not found" }, { status: 404 });
    return NextResponse.json({ messages });
  }
  const sessions = await listChatSessions(email);
  return NextResponse.json({ authed: true, sessions });
}
