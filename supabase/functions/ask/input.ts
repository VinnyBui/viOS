
export const MAX_QUESTION = 500;
const MAX_ANSWER = 2000;

export type Exchange = { question: string; answer: string };

export type Request =
  | { action: "refresh" }
  | { action: "ask"; question: string; today: string; history: Exchange[] };

/// The request, or null when it isn't one. "Today" is the phone's date, taken
/// only within a day of the server's own.
export function parseRequest(body: unknown, now: Date): Request | null {
  if (body === null || typeof body !== "object") return null;
  const b = body as Record<string, unknown>;
  if (b.action === "refresh") return { action: "refresh" };
  if (b.action !== "ask") return null;

  const question = typeof b.question === "string" ? b.question.trim() : "";
  if (!question || [...question].length > MAX_QUESTION) return null;

  const today = b.today;
  if (typeof today !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(today)) return null;
  const at = Date.parse(`${today}T00:00:00Z`);
  if (Number.isNaN(at) || new Date(at).toISOString().slice(0, 10) !== today) return null;
  const server = Date.parse(`${now.toISOString().slice(0, 10)}T00:00:00Z`);
  if (Math.abs(at - server) > 86_400_000) return null;

  const history = b.history ?? [];
  if (!Array.isArray(history)) return null;
  const exchanges: Exchange[] = [];
  for (const h of history.slice(-3)) {
    const q = (h as Record<string, unknown> | null)?.question;
    const a = (h as Record<string, unknown> | null)?.answer;
    if (typeof q !== "string" || typeof a !== "string" || !q.trim() || !a.trim()) return null;
    exchanges.push({ question: q.slice(0, MAX_QUESTION), answer: a.slice(0, MAX_ANSWER) });
  }
  return { action: "ask", question, today, history: exchanges };
}
