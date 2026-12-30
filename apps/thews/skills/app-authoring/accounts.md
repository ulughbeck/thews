# Requests, accounts and settings

## Requests

Any app can send requests, with or without a slot. The status decides what happens:

| Function | A status of 400 or more |
|---|---|
| `sdk.http.get`, `get_all`, `fetch`, `all` | is no failure. Look at `r.status`, or say `?.check()?` |
| `sdk.http.get_json`, `send_json`, `download` | fails, as `check()` does |

`check()` fails with `invalid` for 400 and 422, `denied` for 401 and 403, `not_found` for 404 and 410, `conflict` for 409, `busy` for 429 and a used-up rate limit, and `upstream` for the rest. The
message has the start of the answer. A 401 with an account is `reconnect_required`. A change that got no answer in time is `outcome_unknown`: it may have gone through.

A reply's struct needs only the fields you use. The others are ignored. It isn't a tool's input, so it can rename fields:

```blood part
@derive(std.Json, sdk.Schema) pub struct Item { id: u64, title: str, kind: str, created: str }
@derive(std.Json) struct RawItem { id: u64, title: str = "", @std.Json(rename: "type") kind: str = "", @std.Json(rename: "createdAt") created: str = "" }
@derive(std.Json) struct RawPage { items: Vec<RawItem>, next_cursor: Option<str> }

/// Up to `most` items, over as many pages as that takes.
pub fn items(query: str, most: u64) -> Vec<Item> needs { sdk.Read } fails { sdk.Error } {
    let out: Vec<Item> = []
    let q = escaped(query)
    let next = ""
    loop {
        let page: RawPage = sdk.http.get_json("https://api.example.com/items?q=$q&cursor=${escaped(next)}", slot: "tracker")?
        for x in page.items { if out.len() < most { out.push(Item { id: x.id, title: x.title.clone(), kind: x.kind.clone(), created: x.created.clone() }) } }
        let .Some(more) = page.next_cursor else { return out }
        if more == "" || out.len() >= most { return out }
        next = more
    }
}
/// For a value in an address. Never put text there as it is.
fn escaped(text: str) -> str {
    let out = ""
    std.enc.push_percent(mut out, text, .Component)
    out
}
```

`r.header("link")` and the like read a header in any case. For JSON with `null` in a field, make the field an `Option`. `send_json` gives null for an empty answer, so read that as
`sdk.Json`. Requests at the same time: `sdk.http.get_all(urls)` takes up to 50 and sends 6 at once.

## A slot

An account slot says which credential the app needs and where it may go. Someone links an account in the dashboard. The
app names the slot and never sees the credential.

```blood app
namespace app

const API: str = "https://api.example.com"

@derive(std.Json, sdk.Schema)
pub struct Issue { id: u64, title: str }

pub layer Main: sdk.App needs { sdk.Host } {
    fn manifest() -> sdk.Manifest {
        sdk.Manifest {
            title: "Issues"
            accounts: [
                sdk.SlotDef {
                    name: "tracker", title: "Issue tracker", provider: "example", hosts: [API],
                    methods: [
                        sdk.auth.bearer(guide: "Settings, then Tokens, then New token."),
                        sdk.auth.oauth2("https://example.com/authorize", "https://example.com/token", "issues.read")
                    ]
                }
            ]
            tools: [sdk.tool<sdk.Empty, Vec<Issue>>("list", "Lists open issues.", .Read)]
        }
    }
    fn tool(name: str, _input: sdk.Json) -> sdk.Json fails { sdk.Error } {
        match name { "list" => sdk.json(list()?), _ => fail sdk.no("tool", name) }
    }
}
fn list() -> Vec<Issue> needs { sdk.Read } fails { sdk.Error } { sdk.http.get_json("$API/issues", slot: "tracker")? }
```

- Methods are `bearer`, `header(name)`, `query(name)`, `basic`, `discover`, `oauth2`, `client_credentials`, `custom`, `aws` and
  `browser`. Each takes `name:`, `title:` and `guide:`. Give two methods of one kind different names.
- `hosts` are exact origins, or `https://*.example.com`.
- `hosts` keep the account's credentials in, not the app. A redirect to another address is followed without them, and `stay: true` in a
  request gives it back instead.
- `sdk.http` reaches any address without a slot, also `http://localhost:8080` and your home network. On a server that others can
  reach, private addresses are off unless its owner allows them: `sdk.can("private network")`.
- Apps that name the same `provider`, methods and hosts share accounts.
- With `many: true`, pick one with `account:`, by its ID or its name. `sdk.accounts(slot)` lists them.
- Before you ask for a sign-in, look in `thews.accounts_list` for an account of the same `provider`, and give it to the app with `thews.accounts_link`. It fits when provider,
  hosts and method are the same. Without `many`, it replaces the one that's linked.
- Thews renews an OAuth sign-in by itself, before it ends and after a 401. Don't write that yourself.
- When you change a slot's scopes, accounts from before stay linked with their old rights. Send the person a new link: `accounts_connect` with `account`.
- Without an account, a request fails with `account_required`, and with `reconnect_required` once a sign-in has ended. The message
  has a link where the person fixes it, so pass these errors on with `?`.

## Cookies without a browser

Requests with a profile (`sdk.site`) keep its cookies by themselves. `sdk.http` keeps none, so an app that needs a session there reads
`Set-Cookie`, stores it and sends it as the header `Cookie`. It goes only to the site that the request is for. A sign-in often sets its
cookie together with a redirect: ask for that answer with `stay: true`.

```blood part
fn sign_in() needs { sdk.Write, sdk.Send } fails { sdk.Error } {
    let r = sdk.http.fetch(sdk.http.Request { method: "POST", url: "https://shop.example/login", body: "as=guest", stay: true })?
    let kept: Vec<str> = []
    for h in r.headers { if sdk.lower(h.name) == "set-cookie" { kept.push(h.value[0..h.value.find(";") ?? h.value.len()].clone()) } }
    sdk.kv.set("cookies", std.text.join(kept, "; "))?
}
```

## OAuth

`sdk.auth.discover(url, scopes)` is the one to try first. `url` is the service's issuer, or the address that the token is for, such as
an MCP server. The host reads the rest from the service's documents, and registers itself as a client if the service takes that. When
there are no such documents, write the addresses down with `oauth2`. Otherwise the person enters a client ID once, and the host
offers it again for the next account. The page behind the link shows the redirect address that the service wants, which is `<Thews' address>/oauth/callback`.
Tell the person before that they have to make a client there, and where.

```blood part
pub fn sign_ins() -> Vec<sdk.AuthMethod> {
    [
        sdk.auth.discover("https://accounts.google.com", "https://www.googleapis.com/auth/webmasters", name: "google", params: [("access_type", "offline"), ("prompt", "consent")]),
        // Slack puts a person's own token in a part of its answer, and names their scopes in a parameter of its own.
        sdk.auth.oauth2("https://slack.com/oauth/v2/authorize", "https://slack.com/api/oauth.v2.access", "", name: "slack",
            params: [("user_scope", "search:read")], reply: "authed_user"),
        sdk.auth.client_credentials("https://auth.example.com/token", "reports:read", name: "robot", client_auth: .Basic)
    ]
}
```

| Option | For a service that |
|---|---|
| `client_auth: .Post`, `.Basic`, `.Raw` or `.None` | wants its clients to prove themselves in one way. `.Raw` is Basic without form encoding |
| `separator: ","` | wants something else than spaces between scopes |
| `json: true` | takes token requests as JSON |
| `reply: "authed_user"` | puts the tokens in a member of its answer |
| `params: [("name", "value")]` | knows more parameters for the sign-in address |
| `resource: "https://.."` | names what a token is for. `"-"` keeps a discovered name from being sent |
| `revoke_url: ".."` | takes tokens back. The host calls it when the account is deleted, and finds it by itself with `discover` |
| `issuer: ".."` | says in its answer who it is |
| `pkce: false` | refuses PKCE from clients with a secret. Give `client_auth` too |
| `client_guide: ".."` | needs a client that the person makes there. Say where |

## Anywhere in a request

`custom` takes several fields and says where they go. `{key}` stands for the field `key`. The host fills it in after it has checked the
address, so the app still doesn't see it. It can also sign the request: the app describes what is signed, and never has the key.

```blood part
pub fn keys() -> Vec<sdk.AuthMethod> {
    [
        sdk.auth.custom([sdk.FieldDef { name: "user", title: "User", secret: false }, sdk.FieldDef { name: "key", title: "API key" }],
            [sdk.auth.in_header("Authorization", "Basic {base64({user}/token:{key})}")], name: "pair"),
        // The request goes to https://api.telegram.org/botTOKEN/getMe
        sdk.auth.custom([sdk.FieldDef { name: "token", title: "Bot token" }], [sdk.auth.in_path("TOKEN", "{token}")], name: "bot"),
        sdk.auth.custom([sdk.FieldDef { name: "secret", title: "Signing secret" }], [
            sdk.auth.in_header("X-Time", "{@time}"),
            sdk.auth.in_header("X-Signature", "{hmac_sha256({secret}, {@time}{@method}{@path}{@body})}")
        ], name: "signed"),
        sdk.auth.aws("s3", "eu-central-1", name: "aws")
    ]
}
```

`in_query` and `in_body` work the same way. The parts of a request are `@method`, `@url`, `@path`, `@query`, `@body`, `@body_sha256`,
`@time` in seconds and `@time_ms`. The functions are `base64`, `sha256`, `hmac_sha256` as hex and `hmac_sha256_base64`. `aws` signs with
Signature Version 4.

## Checking an account

Give a slot a `check`, and the host tries new credentials before it saves them. It refuses those that the service answers with 401, and
shows whose account it is. The person can also ask for a check later.

```blood part
pub fn checked() -> sdk.SlotDef {
    sdk.SlotDef {
        name: "tracker", provider: "example", hosts: ["https://api.example.com"], methods: [sdk.auth.bearer()]
        check: sdk.check("https://api.example.com/me", "user.email")
    }
}
```

The second argument is the path of a name in the JSON answer. Use an address that changes nothing and works for every account. For a
service that needs more than one GET, write `check: sdk.own_check()` and add the entry `check(slot, account)` to `Main`. It makes a
request with that account and returns the owner's name. For an MCP server there's `sdk.mcp_check(url)`. Any request that is answered
with 401 marks the account too, until one goes through again.

## WebSockets

`sdk.socket` talks to a service over a connection that stays open. It takes the same slots as a request, and the host adds the credential to the
request that opens it.

```blood part
@derive(std.Json) struct Trade { symbol: str, price: f64 }

/// Follows one symbol until it costs more than `limit`, or the service is quiet for a minute.
pub fn wait_for(symbol: str, limit: f64) -> Option<f64> needs { sdk.Read, sdk.Send } fails { sdk.Error } {
    let s = sdk.socket.open("wss://stream.example.com/v1", slot: "market")?
    s.send_json(sdk.obj().set("subscribe", symbol))?
    while s.receive(60000)? is .Some(m) {
        match m {
            .Text(text) => {
                let t = sdk.raw(text)?.read<Trade>()?
                if t.price > limit {
                    s.close()?
                    return .Some(t.price)
                }
            }
            .Bytes(_) => {}
            .Closed { code, reason } => fail sdk.error("upstream", "The service ended the connection: $code $reason")
        }
    }
    s.close()?
    .None
}
```

- `receive` gives messages in the order in which they came, also those from before the call. `.None` means that nothing came in time. `.Closed`
  is the last one, and then the socket is gone.
- Opening and sending may change something at the other side, so the tool is a `.Write` or `.Destructive` one, or `unchecked` when it
  only subscribes.
- `send` returns when the message is on its way. If it fails with `outcome_unknown`, the service may have it: don't send it again. `not_found` and
  `conflict` mean that it wasn't sent.
- A socket ends with its run, and after a restart of Thews it's gone: `receive` then fails with `conflict`. Open a new one and go on.
- If the service wants its token in a message, use [`sdk.auth.in_body`](#anywhere-in-a-request) in the account's method, or a secret
  [setting](#settings) with the service's address in `hosts`. The app never needs to see it.
- A run can have 16 sockets, and a message up to 8 MB. The host answers pings by itself.

## Settings

What differs from person to person belongs into settings, not into the source. The person fills them in on the app's page.

```blood app
namespace app

pub layer Main: sdk.App needs { sdk.Host } {
    fn manifest() -> sdk.Manifest {
        sdk.Manifest {
            title: "Team news", tools: [sdk.tool<sdk.Empty, u64>("post", "Posts the news to the team's channel.", .Write)]
            settings: [
                sdk.settings.text("team", title: "Team", description: "As it's called in the tracker.")
                sdk.settings.choice("length", ["short", "long"], default: "short")
                sdk.settings.number("most", 1.0, 50.0, title: "Items at most", default: "10")
                sdk.settings.toggle("weekend", title: "Also on weekends")
                sdk.settings.secret("hook", title: "Chat webhook", hosts: ["https://hooks.chat.example"], check: true)
            ]
        }
    }
    fn tool(name: str, _input: sdk.Json) -> sdk.Json fails { sdk.Error } {
        match name { "post" => sdk.json(post(sdk.settings.get("team")?, sdk.settings.get("most")?)?), _ => fail sdk.no("tool", name) }
    }
    fn setting(_name: str) fails { sdk.Error } { let _ = post("Hello from Thews", 1)? }
}
fn post(text: str, count: u64) -> u64 needs { sdk.Read, sdk.Send } fails { sdk.Error } {
    let secret: str = sdk.settings.get("hook")?
    sdk.http.fetch(sdk.http.Request { method: "POST", url: "https://hooks.chat.example/in/$secret", body: "$text ($count)" })?.check()?.status
}
```

- `get<T>` reads one. A setting that the app needs and nobody filled in fails with `setting_required`, and the message tells an agent what the
  person has to set and where. For one with `optional: true`, `find<T>` gives an `Option`. The host has checked a value before it saved it.
- A secret never reaches the app. `get` gives a stand-in, which works only in this run. Put it into a request's address, headers or body, and the host
  replaces it if the request goes to the setting's `hosts`. In JSON and forms it's escaped as needed. Anywhere else it's only text.
- `env: "GITHUB_TOKEN"` gives a setting to every program that the app starts, as that variable.
- `sdk.settings.sign(name, text)` signs with a secret, for services that want signed requests. `sdk.settings.generated` is a secret that Thews makes and
  the person can copy. `secret:` on a webhook names the one that its sender signs with.
- `sdk.settings.jwt(name, claims, "ES256", "key-id")` signs a token with a private key, also with `RS256`. The person pastes the whole PEM file as one line of Base64.
- `check: true` adds a button that runs the app's `setting` entry. Fail with what's wrong.
- For signing in to a service, use a [slot](#a-slot). Accounts are shared between apps and can be renewed.
