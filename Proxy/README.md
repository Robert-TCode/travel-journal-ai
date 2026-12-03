# Claude relay

A Cloudflare Worker between the app and the Claude API. It holds the Anthropic API key, so the app never ships one,
and relays only what the app needs: `POST /v1/messages`, for the models in `ALLOWED_MODELS`, from callers that send
the app's token in `X-App-Token`. Bodies and streamed responses pass through untouched; nothing is stored or logged.

The app's token is in the app binary and can be extracted. It opens this relay for one endpoint and one model, not
the API key. Set a monthly spend limit for the key's workspace in the Anthropic Console, and rotate the token if it
leaks: `wrangler secret put APP_TOKEN`, then a new `CLAUDE_APP_TOKEN` in `Config/Signing.local.xcconfig`.

App Attest (`AuthMode.appAttest` in ClaudeForFoundationModels) would make this relay unnecessary, but Apple doesn't
offer the capability to free development teams.

## Deploy

```sh
cd Proxy
npm install
npx wrangler login
npx wrangler secret put ANTHROPIC_API_KEY   # a key from the Anthropic Console
npx wrangler secret put APP_TOKEN           # any long random string, e.g. `openssl rand -hex 32`
npx wrangler deploy
```

Then set `CLAUDE_RELAY_HOST` (the `*.workers.dev` host `deploy` prints) and `CLAUDE_APP_TOKEN` in
`Config/Signing.local.xcconfig`.

## Test

```sh
npm test
```

The tests run the relay against a fake API, with Node's own test runner.
