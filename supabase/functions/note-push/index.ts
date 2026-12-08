// Notifies someone the moment a friend sends them a note. The push also wakes
// the app in the background so their widget shows the note straight away.
//
// Called by a Database Webhook on inserts into public.messages. Setup and the
// secrets it needs are in supabase/PUSH.md.

type Message = { id: string };

type WebhookPayload = {
  type: "INSERT" | "UPDATE" | "DELETE";
  table: string;
  record: Message | null;
};

type Target = {
  token: string;
  sandbox: boolean;
  sender_name: string | null;
  body: string;
};

function env(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new Error(`Missing secret ${name}`);
  return value;
}

// ---------------------------------------------------------------------------
// Database, through the service role.
// ---------------------------------------------------------------------------

function serviceKey(): string {
  // SERVICE_KEY lets you supply a secret key (sb_secret_...) if the project's
  // legacy service_role key is turned off.
  return Deno.env.get("SERVICE_KEY") ?? env("SUPABASE_SERVICE_ROLE_KEY");
}

async function rpc<T>(name: string, args: Record<string, unknown>): Promise<T> {
  const key = serviceKey();
  const headers: Record<string, string> = {
    apikey: key,
    "Content-Type": "application/json",
  };
  // Legacy keys are JWTs and go in Authorization too; new secret keys don't.
  if (key.startsWith("eyJ")) headers.Authorization = `Bearer ${key}`;
  const response = await fetch(`${env("SUPABASE_URL")}/rest/v1/rpc/${name}`, {
    method: "POST",
    headers,
    body: JSON.stringify(args),
  });
  if (!response.ok) {
    throw new Error(`${name} failed: ${response.status} ${await response.text()}`);
  }
  const text = await response.text();
  return (text ? JSON.parse(text) : null) as T;
}

// ---------------------------------------------------------------------------
// Apple Push Notification service.
// ---------------------------------------------------------------------------

function base64url(bytes: Uint8Array | string): string {
  const raw = typeof bytes === "string"
    ? bytes
    : String.fromCharCode(...bytes);
  return btoa(raw).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

let cachedToken: { jwt: string; madeAt: number } | null = null;

/// Apple's auth token: a JWT signed with the .p8 key, reusable for up to an
/// hour (and not to be remade more than every 20 minutes).
async function apnsJwt(): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cachedToken && now - cachedToken.madeAt < 40 * 60) return cachedToken.jwt;

  const pem = env("APNS_KEY")
    .replace(/-----[A-Z ]+-----/g, "")
    .replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8",
    der,
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["sign"],
  );
  const header = base64url(JSON.stringify({ alg: "ES256", kid: env("APNS_KEY_ID") }));
  const claims = base64url(JSON.stringify({ iss: env("APNS_TEAM_ID"), iat: now }));
  const signature = new Uint8Array(
    await crypto.subtle.sign(
      { name: "ECDSA", hash: "SHA-256" },
      key,
      new TextEncoder().encode(`${header}.${claims}`),
    ),
  );
  const jwt = `${header}.${claims}.${base64url(signature)}`;
  cachedToken = { jwt, madeAt: now };
  return jwt;
}

/// Sends one notification; returns Apple's reason when it fails.
async function send(
  token: string,
  sandbox: boolean,
  payload: unknown,
  collapseId: string,
): Promise<string | null> {
  const host = sandbox ? "api.sandbox.push.apple.com" : "api.push.apple.com";
  const response = await fetch(`https://${host}/3/device/${token}`, {
    method: "POST",
    headers: {
      authorization: `bearer ${await apnsJwt()}`,
      "apns-topic": Deno.env.get("APNS_TOPIC") ?? "com.justdev.within",
      "apns-push-type": "alert",
      "apns-priority": "10",
      // Notes last a day; no point delivering one after that.
      "apns-expiration": String(Math.floor(Date.now() / 1000) + 24 * 60 * 60),
      "apns-collapse-id": collapseId,
    },
    body: JSON.stringify(payload),
  });
  if (response.ok) return null;
  const text = await response.text();
  try {
    return (JSON.parse(text) as { reason?: string }).reason ?? `HTTP ${response.status}`;
  } catch {
    return `HTTP ${response.status}`;
  }
}

// ---------------------------------------------------------------------------

Deno.serve(async (request) => {
  // The webhook sends this header; anyone else is turned away.
  if (request.headers.get("x-webhook-secret") !== env("WEBHOOK_SECRET")) {
    return new Response("Forbidden", { status: 403 });
  }

  const payload = (await request.json()) as WebhookPayload;
  const message = payload.record;
  if (payload.type !== "INSERT" || payload.table !== "messages" || !message) {
    return new Response("Ignored");
  }

  const targets = await rpc<Target[]>("note_push_targets", {
    message_id: message.id,
  });
  if (!targets?.length) return new Response("Nobody to notify");

  const forget: string[] = [];
  for (const target of targets) {
    const notification = {
      aps: {
        alert: {
          // "Maya has sent you a note", with the note itself underneath
          // (hidden on the Lock Screen if the phone hides previews).
          title: `${target.sender_name ?? "A friend"} has sent you a note`,
          body: `“${target.body}”`,
        },
        sound: "default",
        "thread-id": "notes",
        // Wakes the app in the background to refresh the widget.
        "content-available": 1,
      },
    };
    let reason = await send(target.token, target.sandbox, notification, message.id);
    // Builds from Xcode use the sandbox, TestFlight and the App Store don't;
    // a token sent to the wrong one comes back as BadDeviceToken.
    if (reason === "BadDeviceToken") {
      reason = await send(target.token, !target.sandbox, notification, message.id);
    }
    if (reason === "BadDeviceToken" || reason === "Unregistered") {
      forget.push(target.token);
    } else if (reason) {
      console.error("APNs failed", reason);
    }
  }

  if (forget.length) await rpc("forget_push_tokens", { tokens: forget });
  return new Response(`Sent ${targets.length - forget.length}`);
});
