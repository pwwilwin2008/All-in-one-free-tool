import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
function kolkataDate() {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone: "Asia/Kolkata", year: "numeric", month: "2-digit", day: "2-digit",
  }).formatToParts(new Date());
  const p: Record<string,string> = {};
  for (const x of parts) p[x.type] = x.value;
  return `${p.year}-${p.month}-${p.day}`;
}
async function keyedHash(value: string, secret: string) {
  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey("raw", enc.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const sig = await crypto.subtle.sign("HMAC", key, enc.encode(value));
  return Array.from(new Uint8Array(sig)).map(x => x.toString(16).padStart(2,"0")).join("");
}
Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return Response.json({ error: "Method not allowed" }, { status: 405, headers: cors });
  try {
    const { count } = await req.json();
    if (!Number.isInteger(count) || count < 1 || count > 5) return Response.json({ error: "Invalid action count" }, { status: 400, headers: cors });
    const ip = req.headers.get("cf-connecting-ip") || req.headers.get("x-real-ip") || req.headers.get("x-forwarded-for")?.split(",")[0]?.trim();
    if (!ip) return Response.json({ error: "Could not identify request source" }, { status: 400, headers: cors });
    const url = Deno.env.get("SUPABASE_URL")!;
    const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const admin = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } });
    // Keyed with a private secret so stored values cannot be reversed by trying every IP address.
    const ipHash = await keyedHash(ip, Deno.env.get("IP_HASH_SALT") || key);
    const { data, error } = await admin.rpc("consume_daily_action", {
      p_ip_hash: ipHash, p_usage_date: kolkataDate(), p_count: count,
    });
    if (error) throw error;
    const row = data?.[0] || { allowed: false, remaining: 0 };
    return Response.json(row, { headers: { ...cors, "Cache-Control": "no-store" } });
  } catch (e) {
    console.error(e);
    return Response.json({ error: "Quota service failed" }, { status: 500, headers: cors });
  }
});
