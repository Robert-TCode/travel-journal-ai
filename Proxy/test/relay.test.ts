import { test } from "node:test";
import assert from "node:assert/strict";
import { relay, type Env } from "../src/relay.ts";

const env: Env = { ANTHROPIC_API_KEY: "sk-test", APP_TOKEN: "app-token", ALLOWED_MODELS: "claude-opus-5-5", UPSTREAM: "https://upstream.test" };

function request(options: { path?: string; method?: string; token?: string | null; body?: string; headers?: Record<string, string> } = {}) {
  const headers = new Headers({ "content-type": "application/json", "anthropic-version": "2023-06-01", ...options.headers });
  if (options.token !== null) headers.set("x-app-token", options.token ?? "app-token");
  return new Request(`https://relay.test${options.path ?? "/v1/messages"}`, {
    method: options.method ?? "POST",
    headers,
    body: (options.method ?? "POST") === "POST" ? (options.body ?? JSON.stringify({ model: "claude-opus-5-5", max_tokens: 10, messages: [] })) : undefined,
  });
}

/** Records what reached the API, and answers like it. */
function upstream() {
  const calls: { url: string; headers: Headers; body: string }[] = [];
  const fetcher = (async (url: string, init: RequestInit) => {
    calls.push({ url, headers: new Headers(init.headers), body: String(init.body) });
    return new Response("event: message_stop\n\n", { status: 200, headers: { "content-type": "text/event-stream" } });
  }) as typeof fetch;
  return { calls, fetcher };
}

test("relays a message request with the API key and the app's API headers", async () => {
  const { calls, fetcher } = upstream();
  const response = await relay(request({ headers: { "anthropic-beta": "server-side-fallback-2026-07-01" } }), env, fetcher);

  assert.equal(response.status, 200);
  assert.equal(response.headers.get("content-type"), "text/event-stream");
  assert.equal(calls[0].url, "https://upstream.test/v1/messages");
  assert.equal(calls[0].headers.get("x-api-key"), "sk-test");
  assert.equal(calls[0].headers.get("anthropic-beta"), "server-side-fallback-2026-07-01");
  assert.equal(calls[0].headers.get("anthropic-version"), "2023-06-01");
});

test("never forwards the app token or a key the caller sent", async () => {
  const { calls, fetcher } = upstream();
  await relay(request({ headers: { "x-api-key": "sk-caller", authorization: "Bearer caller" } }), env, fetcher);

  assert.equal(calls[0].headers.get("x-app-token"), null);
  assert.equal(calls[0].headers.get("authorization"), null);
  assert.equal(calls[0].headers.get("x-api-key"), "sk-test");
});

test("rejects a missing or wrong app token without calling the API", async () => {
  const { calls, fetcher } = upstream();
  assert.equal((await relay(request({ token: null }), env, fetcher)).status, 401);
  assert.equal((await relay(request({ token: "app-tokem" }), env, fetcher)).status, 401);
  assert.equal((await relay(request({ token: "app-token-longer" }), env, fetcher)).status, 401);
  assert.equal(calls.length, 0);
});

test("relays only POST /v1/messages", async () => {
  const { calls, fetcher } = upstream();
  assert.equal((await relay(request({ path: "/v1/models", method: "GET" }), env, fetcher)).status, 404);
  assert.equal((await relay(request({ path: "/v1/messages/batches" }), env, fetcher)).status, 404);
  assert.equal(calls.length, 0);
});

test("rejects models the app doesn't use, so a leaked token can't run up a bill on others", async () => {
  const { calls, fetcher } = upstream();
  const response = await relay(request({ body: JSON.stringify({ model: "claude-fable-5-2", messages: [] }) }), env, fetcher);

  assert.equal(response.status, 403);
  assert.equal((await response.json()).error.type, "permission_error");
  assert.equal(calls.length, 0);
});

test("rejects a body that isn't JSON", async () => {
  const { fetcher } = upstream();
  assert.equal((await relay(request({ body: "not json" }), env, fetcher)).status, 400);
});
