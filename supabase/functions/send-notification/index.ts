// supabase/functions/send-notification/index.ts
import { createClient } from "@supabase/supabase-js";

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
);

Deno.serve(async (req) => {
  const body = await req.json();

  console.log("WEBHOOK BODY:", JSON.stringify(body));

  const record = body.record;

  // ── Skip if no conversation ───────────────────────────
  if (!record?.conversation_id || !record?.user_id) {
    return new Response("Missing fields", { status: 400 });
  }

  // ── Get sender's username ─────────────────────────────
  const { data: sender } = await supabase
    .from("profiles")
    .select("username")
    .eq("id", record.user_id)
    .single();

  // ── Get OTHER participant via conversation_participants ─
  const { data: participants } = await supabase
    .from("conversation_participants")
    .select("user_id")
    .eq("conversation_id", record.conversation_id);

  const recipientId = participants
    ?.map((p: any) => p.user_id)
    .find((id: string) => id !== record.user_id);

  if (!recipientId) {
    return new Response("No recipient", { status: 200 });
  }

  // ── Get recipient's FCM token ─────────────────────────
  const { data: recipient } = await supabase
    .from("profiles")
    .select("fcm_token")
    .eq("id", recipientId)
    .single();

  if (!recipient?.fcm_token) {
    console.log("No FCM token for recipient:", recipientId);
    return new Response("No token", { status: 200 });
  }

  // ── Send FCM notification ─────────────────────────────
  const projectId = Deno.env.get("FIREBASE_PROJECT_ID")!;
  const accessToken = await getFirebaseAccessToken();

  const payload = {
    message: {
      token: recipient.fcm_token,
      notification: {
        title: sender?.username ?? "New message",
        body: record.image_url
          ? "📷 Sent an image"
          : record.content?.slice(0, 100),
      },
      data: {
        conversation_id: record.conversation_id,
        sender_id: record.user_id,
      },
      android: {
        priority: "high",
        notification: { sound: "default", channel_id: "messages" },
      },
      apns: {
        payload: { aps: { sound: "default", badge: 1 } },
      },
    },
  };

  const res = await fetch(
    `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: `Bearer ${accessToken}`,
      },
      body: JSON.stringify(payload),
    }
  );

  const result = await res.json();
  console.log("FCM result:", JSON.stringify(result));
  return new Response(JSON.stringify(result), { status: 200 });
});

async function getFirebaseAccessToken(): Promise<string> {
  const serviceAccount = JSON.parse(Deno.env.get("FIREBASE_SERVICE_ACCOUNT")!);

  const header = btoa(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const now = Math.floor(Date.now() / 1000);
  const claim = btoa(
    JSON.stringify({
      iss: serviceAccount.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      iat: now,
      exp: now + 3600,
    })
  );

  const keyData = serviceAccount.private_key
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\n/g, "");

  const binaryKey = Uint8Array.from(atob(keyData), (c) => c.charCodeAt(0));
  const cryptoKey = await crypto.subtle.importKey(
    "pkcs8",
    binaryKey,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"]
  );

  const signingInput = `${header}.${claim}`;
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    cryptoKey,
    new TextEncoder().encode(signingInput)
  );

  const jwt = `${signingInput}.${btoa(
    String.fromCharCode(...new Uint8Array(signature))
  )
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=/g, "")}`;

  const tokenRes = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: `grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer&assertion=${jwt}`,
  });

  const { access_token } = await tokenRes.json();
  return access_token;
}