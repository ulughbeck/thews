# journeys

End-to-end tests that use Thews the way people and agents do. Each journey starts its own `thews serve` and `fixture` on free
loopback ports with an empty data folder, and uses only the dashboard's forms, the JSON API, MCP over HTTP and stdio, and
the `thews` command. Results are checked from outside, also in the fixture's own request log.

## Run

```sh
scripts/build            # makes bin/thews
scripts/journeys             # every journey, three at a time, about three minutes
scripts/journeys agent oauth # some of them
scripts/journeys --list
```

Each journey prints one line: `pass`, `skip` with why, or `FAIL` with the first thing that was wrong. The exit status is
1 if any failed. Everything is written under `.tmp/journeys` and deleted at the end, also after a failure or Ctrl-C. A
journey also fails when a process it started is still there after its server has stopped.

| Variable | |
|---|---|
| `THEWS_BIN` | Another `thews` to test. `bin/thews` by default |
| `THEWS_BROWSER_ENGINE` | The browser for `browser` and `pages`: `auto` by default, a path, or `none` to skip it. It has to be there already: `scripts/browser` gets it |

## Journeys

| Name | |
|---|---|
| `start` | Pair, write an app, see its compile error, fix and deploy it, run its tools, sign out |
| `agent` | MCP tools and skills, a write that waits, approval, denial, two answers at once, everything an agent might try to approve itself, the same over stdio |
| `restart` | SIGTERM and SIGKILL while calls wait, then approval and exactly one write. A kill in the middle of a change ends as unknown |
| `execute` | A program with two approvals and a kill between them, a handled denial, a compile error |
| `secrets` | Bearer, header and query credentials go to one host only, and never show in results, pages, the API, logs or any file. The same over a WebSocket, which stays open while its run waits and is opened again after a kill. Guesses aren't confirmed |
| `sites` | Alice and Bob on one site without a browser: sign-in, notes, redirects, expiry, a page that needs scripts, and no browser process |
| `oauth` | PKCE, a denied sign-in, forged and repeated callbacks, four calls sharing one refresh, a grant the provider dropped |
| `imports` | Apps from the fixture's OpenAPI document and MCP server, plain and as an event stream |
| `versions` | Data across versions and rollback, a `read` tool that writes, and an agent's versions, which go live at once |
| `background` | A schedule by hand and on the clock, a workflow that sleeps and asks across restarts, events, signed webhooks |
| `scope` | An agent with one app can't see, call, read or deploy another, also through programs, other apps and events. An app reaches only the apps it lists. Revoking |
| `data` | 20 MB through an app and 60 MB past it, compared by hash, a form with a file, rows and files after a crash, migrations that apply, fail and go back, requests and tool calls at the same time, the cache |
| `hostile` | Foreign Host and Origin, CSRF, every API route without a token, odd paths and sizes |
| `pages` | An app's own page: its policy and module, live queries, calls that need a click, a new version, signing out, and the same page used in the browser |
| `browser` | The same site in the browser: signing in through the live view, scripts, clicks, screenshots, recorded requests, code between steps, two runs in one profile, a watched page, WebMCP, blocked hosts, separate profiles, exploring |

## An independent MCP client

`tests/mcp-client.sh` checks a server that's already running with the official MCP Python SDK, in its current and its
older mode, over HTTP and stdio. It needs `uv`, which downloads the SDK.

```sh
THEWS_DATA=.local tests/mcp-client.sh
```

## Write one

Add a function to a `src/j_NAME.blood`, and its name to `Journey` and `JOURNEYS` in `src/main.blood`. It gets a `World`,
which is linear, so the processes and files can't be forgotten. `Browser` fills in only fields that a page's form has, and
`Agent` speaks MCP. The apps are in `apps/*.blood.txt`, where `SITE_A` and `SITE_B` stand for the fixture's two origins.
When a journey fails, find out whether the test or the product is wrong before changing either.
