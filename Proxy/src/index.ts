import { relay, type Env } from "./relay.ts";

export default {
  fetch: (request: Request, env: Env) => relay(request, env),
};
