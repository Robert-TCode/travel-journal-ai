// The relay between the app and the Claude API. It holds the API key, so the app never does,
// and it only lets through what the app needs: one endpoint and the models it uses.

export interface Env {
  /** The Anthropic API key, set with `wrangler secret put ANTHROPIC_API_KEY`. */
  ANTHROPIC_API_KEY: string;
  /** The token the app sends in X-App-Token, set with `wrangler secret put APP_TOKEN`. */
  APP_TOKEN: string;
  /** Comma-separated model IDs the app may ask for. */
  ALLOWED_MODELS: string;
  /** Where requests go; only tests change it. */
  UPSTREAM?: string;
}

const ANTHROPIC_API = "https://api.anthropic.com";
/** Headers the API needs from the app. Anything else, credentials included, stays behind. */
const FORWARDED_HEADERS = ["anthropic-version", "anthropic-beta", "content-type", "accept"];

export async function relay(request: Request, env: Env, fetcher: typeof fetch = fetch): Promise<Response> {
  const url = new URL(request.url);
  if (request.method !== "POST" || url.pathname !== "/v1/messages") {
    return error(404, "not_found", "Only POST /v1/messages is relayed.");
  }
  if (!env.APP_TOKEN || !constantTimeEqual(request.headers.get("x-app-token") ?? "", env.APP_TOKEN)) {
    return error(401, "authentication_error", "Missing or wrong app token.");
  }

  const body = await request.text();
  let model: unknown;
  try {
    model = JSON.parse(body).model;
  } catch {
    return error(400, "invalid_request_error", "The body is not JSON.");
  }
  const allowed = env.ALLOWED_MODELS.split(",").map((id) => id.trim()).filter(Boolean);
  if (typeof model !== "string" || !allowed.includes(model)) {
    return error(403, "permission_error", `Model ${String(model)} is not allowed through this relay.`);
  }

  const headers = new Headers({ "x-api-key": env.ANTHROPIC_API_KEY });
  for (const name of FORWARDED_HEADERS) {
    const value = request.headers.get(name);
    if (value !== null) headers.set(name, value);
  }
  // The body is passed through untouched and the response is streamed back as it arrives.
  const upstream = await fetcher(`${env.UPSTREAM ?? ANTHROPIC_API}/v1/messages`, { method: "POST", headers, body });
  return new Response(upstream.body, { status: upstream.status, headers: upstream.headers });
}

/** Same shape as the API's own errors, so the app's client reports them like any other. */
function error(status: number, type: string, message: string): Response {
  return Response.json({ type: "error", error: { type, message } }, { status });
}

/** Compares every byte whatever the input, so response timing doesn't reveal how much of a guess was right. */
function constantTimeEqual(a: string, b: string): boolean {
  const left = new TextEncoder().encode(a);
  const right = new TextEncoder().encode(b);
  let difference = left.length ^ right.length;
  for (let i = 0; i < Math.max(left.length, right.length); i++) {
    difference |= (left[i % (left.length || 1)] ?? 0) ^ (right[i % (right.length || 1)] ?? 0);
  }
  return difference === 0;
}
