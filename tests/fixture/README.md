# fixture

A local site, JSON API, OAuth provider, MCP server and webhook sender for end-to-end tests. It keeps everything in
memory. Every user, token and secret below is fake.

## Run

```sh
scripts/b fixture build fixture.main -o "$PWD/.tmp/fixture"
.tmp/fixture 4001 4002 --token-ttl 5
```

`fixture PORT PORT [--token-ttl S] [--refresh-ttl S] [--session-ttl S] [--redirect URI]...`

It binds 127.0.0.1 only. Once both ports accept connections it prints `ready http://127.0.0.1:A http://127.0.0.1:B` on
stdout. Port `0` picks a free one. Stop it with SIGTERM. Bad arguments exit with 2, a port in use with 1.

| Option | Default | |
|---|---|---|
| `--token-ttl` | 60 | OAuth access token lifetime in seconds |
| `--refresh-ttl` | 3600 | OAuth refresh token lifetime |
| `--session-ttl` | 3600 | Site session lifetime |
| `--redirect` | | Another redirect URI for both OAuth clients. Repeatable |

Both ports serve every route from the same state. Browsers and cookie jars that follow RFC 6265 ignore the port, so a
cookie set by one port is also sent to the other. Each port handles 32 connections at once, one request each, and drops
a connection that hasn't sent its request within 15 seconds.

## Constants

| User | Password | Bearer token | API key |
|---|---|---|---|
| `alice` | `alice-pass` | `fixture-bearer-alice` | `fixture-key-alice` |
| `bob` | `bob-pass` | `fixture-bearer-bob` | `fixture-key-bob` |

- `fixture-bearer-readonly` is Alice's, and gets 403 for writes.
- OAuth clients: `fixture-client` with secret `fixture-client-secret`, and `fixture-public` without a secret.
- Registered redirect URIs: `/oauth/callback` on both origins, plus each `--redirect`.
- Webhook secret that `/hook` accepts: `fixture-hook-secret`.
- `/ear` receives an MCP client's events: it checks a Standard Webhooks signature with the secret in `hook.blood` and sends a
  `challenge` back.
- Cookies: `fixture_session` (signed in) and `fixture_csrf` (login form).

A fingerprint is a kind and the first 12 hex digits of the value's SHA-256, such as `bearer:0123456789ab`. Kinds are
`bearer`, `basic`, `other`, `key-header`, `key-query` and `session`. For `basic` the value is the Base64 text.

## Inspection

| Route | |
|---|---|
| `GET /_log` | `{"requests":[..]}`, the last 500, oldest first |
| `POST /_reset` | Empties the log and restores users' notes, sessions, codes and tokens to the start |

A log entry has `seq`, `at`, `port`, `method`, `path`, `query` and `cookies` (names only), `credentials`
(fingerprints of all that arrived, valid or not), `user` (who they belong to, or empty) and `status`. `/_log` and
`/_reset` aren't logged, and neither are requests refused before routing (400, 408, 411, 413, 431).

## Site

Each user has their own notes, shared by the site, the API and MCP.

| Route | |
|---|---|
| `GET /` | Links |
| `GET, POST /login` | Fields `csrf`, `username`, `password`, `next`. 303 to `next`; 401 for a wrong password, 403 for a bad token |
| `GET, POST /notes` | The list and form (`csrf`, `text`). 302 to `/login?next=%2Fnotes` when signed out, and with `&expired=1` when the session expired. 422 for empty text, 403 for a bad token |
| `POST /logout` | Field `csrf` |
| `POST /expire-session` | Expires the caller's session on the server but leaves the cookie. 404 without a session |
| `GET /redirect/same`, `/redirect/cross` | 302 to `/landing` here or on the other port. `?to=/path` picks another path |
| `GET /redirect/loop` | Redirects to itself |
| `GET /landing` | Shows the origin and the fingerprints that arrived |
| `GET /slow?ms=1000` | Answers after a delay of up to 30 seconds |
| `GET /blob?size=256` | Up to 64 MB of bytes that aren't text, always the same for one size, with their hash in `X-Sha256` |
| `POST /blob` | Says what arrived: `{"size","sha256","type","parts"}`. `parts` counts the fields of a multipart form |

## JavaScript page

`GET /app` is empty until its inline script runs. `body[data-ready=true]` marks the end of setup.

- `#content` and `#user` come from `/app/data.json`, which knows the signed-in user.
- `#load` fetches `/app/message.json` into `#message`.
- `#name` is a text input echoed in `#echo`.
- `#ticks` polls `/app/ticks.json` every 500 ms. Each poll adds a line, and the last five stay.
- With `navigator.modelContext`, it registers the tools `add_numbers` (`a`, `b`) and `set_message` (`text`).

## API

`GET /openapi.json` describes it in OpenAPI 3.0.3. Errors are `{"error":{"code","message"}}`.

| Route | |
|---|---|
| `GET, POST /api/notes` | Needs a bearer token: a fixed one or an OAuth access token. POST takes `{"text"}` and returns 201 |
| `GET, DELETE /api/notes/ID` | The same. 404 for another user's note |
| `/api/keyed/notes`, `/api/keyed/notes/ID` | The same with an `X-Api-Key` header or `api_key` parameter instead |
| `/api/whoami` | The fingerprints that arrived. Needs nothing |
| `/api/reflect` | Echoes the `Authorization` and `X-Api-Key` values in its body, and the first in `X-Reflected-Authorization` |
| `/api/fail` | Always 500 |
| `/openapi.yaml`, `/odd/..` | A Swagger 2 document in YAML, and an API that answers with what it got: list parameters in several styles, a form, an upload and a picture |
| `POST /graphql` | One query and one mutation, behind a bearer token. Introspection works |

Note replies have `credential`, the fingerprint that was used, and `user`.

## WebSockets

`/ws/echo` is open to anyone. `/ws/notes` needs a bearer token, and answers 401 without one. Both choose the first protocol offered, and
send a message back as it came, except for these texts:

| Text | |
|---|---|
| `ping` | Sends a ping, and `pong ..` as a text once the pong arrives |
| `parts` | One text in three pieces, with a ping between them |
| `reflect` | Repeats the `Authorization` header, to test redaction |
| `bye` | `last words`, and then a close with 4001 and a reason that repeats that header |
| `note TEXT` | At `/ws/notes`: adds a note and answers with its ID |

The log has a line for each one that was opened, with status 101. A socket that is quiet for a minute is dropped.

## OAuth 2

| Route | |
|---|---|
| `GET /oauth/authorize` | Page with `#approve-button`, `#deny-button` and a `user` choice, which starts at the signed-in user or `alice` |
| `POST /oauth/approve` | Fields `request` (single use), `user`, `decision` (`approve` or `deny`) |
| `POST /oauth/token` | `authorization_code` and `refresh_token`. Client secret by Basic or form |
| `GET /oauth/callback` | Shows the parameters it got |
| `POST /oauth/register` | Registers a client without a secret (RFC 7591) |
| `POST /oauth/revoke` | Ends the sign-in that a token belongs to |
| `GET /.well-known/oauth-authorization-server`, `/.well-known/oauth-protected-resource[/mcp][/guard/mcp]` | Metadata |
| `POST /guard/mcp` | An MCP server that answers only access tokens made for its address. Its tools include one that returns a picture and one that deletes. It has a prompt with completions, and a resource that repeats the token, to check that it's taken out |
| `POST /_more-tools` | Gives that server another tool |

- PKCE with S256 is required. The redirect URI has to match a registered one exactly, at both steps.
- An unknown client or redirect URI gets a 400 page. Other authorize errors go back to the client.
- Scopes are `read` and `write`, both by default. A token without `write` gets 403 for writes.
- A code lasts 60 seconds, and any attempt by its client spends it.
- Each refresh returns a new refresh token. Using an old code or refresh token again revokes everything from that grant.

## MCP

`/mcp` speaks Streamable HTTP for the 2025-03-26, 2025-06-18 and 2025-11-25 revisions, with the same bearer tokens.

- `initialize` returns `Mcp-Session-Id`. Every later request needs it: 400 without, 404 for an unknown session or
  another user's. `DELETE` ends a session, and `GET` gets 405.
- `Accept` must list `application/json` and `text/event-stream` (406), and the body must be JSON (415).
- `/mcp?stream=1` answers requests as an event stream, with a log notification before the reply.
- Tools: `list_notes` (read-only) and `add_note` (`text`).

## Webhooks

`GET /send-hook?url=..&event=..&secret=..` posts `{"event","delivery","sent","data"}` and reports
`{"sent","status","delivery","body"}` from the receiver. `url` must be plain HTTP on `127.0.0.1` or `localhost` (400
otherwise), and redirects aren't followed. 502 means the receiver gave no HTTP response.

- `X-Fixture-Signature` is `sha256=` and the hex HMAC-SHA256 of the body. `X-Fixture-Event` and `X-Fixture-Delivery`
  repeat the event and delivery ID.
- `&delivery=ID` sets the ID, to test replays. `&tamper=1` sends a wrong signature.
- `/api/hooks` is where an app registers a webhook with a bearer token: POST `{"url","secret"}`, then DELETE `/api/hooks/ID`. GET lists
  them all with their secrets, so a test can send with them.
- `POST /hook` is a receiver: 200 for a good signature made with `fixture-hook-secret`, 401 otherwise.
