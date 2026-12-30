# Websites and browsers

The skill `sites` says how to find out what a site does, and which way to take. This is the reference for writing it down.

## Without a browser

`sdk.site` reads pages and posts forms with a signed-in profile, without a browser. Give the slot the `browser` method.
`page.text` has the readable text, `page.links` the links and `page.forms` the forms. `submit` keeps a form's hidden fields. A page that
doesn't exist is no failure: look at `page.status`. A redirect to an address outside the slot is followed without the profile's cookies.

```blood part
pub fn comment(text: str) -> str needs { sdk.Read, sdk.Send } fails { sdk.Error } {
    let page = sdk.site.get("forum", "https://forum.example.com/t/1")?
    if page.url.contains("/login") { fail sdk.error("denied", "Sign in to the forum profile again") }
    let fields = Map.new()
    fields.insert("body", text.clone())
    sdk.site.submit("forum", page.url, "reply", fields)?.title
}
```

When `page.needs_js` is true, look for the JSON endpoint the page loads its data from, and read it with `sdk.site.get_json`. It uses
the same session, also while a page of the profile is open.

Some sites send a token of their own along, which they keep in `localStorage`:

```blood part
pub fn orders() -> sdk.Json needs { sdk.Read, sdk.Send } fails { sdk.Error } {
    let headers = Map.new()
    headers.insert("Authorization", "Bearer ${sdk.site.storage("shop", "token")? ?? ""}")
    let r = sdk.site.fetch(sdk.http.Request { slot: "shop", url: "https://shop.example.com/api/orders", headers: move headers })?
    if r.status == 401 { fail sdk.error("reconnect_required", "Open the shop's profile and sign in again") }
    r.check()?.json<sdk.Json>()?
}
```

It's the value from when a page of the site was open last. If it's too old, open the page once and read it again. What a site keeps elsewhere, such as in `sessionStorage`, only a
page can read: `p.evaluate`.

## Pages in a browser

`sdk.browser` is for what only the page itself can do. A page stays open until the run ends, and your code decides after each step what
comes next. It's slow, and a site can block it, so first look for a request that works without one: see
[Finding out how a site works](#finding-out-how-a-site-works). Not every host has a browser, so check first:

```blood part
pub fn latest() -> str needs { sdk.Read, sdk.Send } fails { sdk.Error } {
    if !sdk.can("browser")? { fail sdk.error("unsupported", "This needs a host with a browser") }
    let p = sdk.browser.open("forum", "/inbox")?
    p.wait("#threads")?
    // The page's own request has cleaner data than its text.
    let reply = p.response_to(sdk.browser.Match { path: "/api/threads" }) { try p.click("#refresh") }?
    if reply.json<sdk.Json>()?.get("unread").as_i64()? == 0 { return "Nothing new" }
    p.click("#threads li:first-child a")?
    p.text("article")?
}
```

- Looking needs only `sdk.Read`: `goto`, `back`, `forward`, `reload`, `place`, `wait`, `wait_idle`, `text`, `snapshot`, `screenshot`,
  `hover`, `scroll`, `popups`, `wait_response`, `network` and `tools`. A tool that returns a `screenshot` shows it to the agent.
- Acting needs `sdk.Send`: `click`, `fill`, `press`, `select`, `drag`, `evaluate`, `dialog`, `upload`, `download`, `fetch` and `call_tool`. One that fails
  with `outcome_unknown` may have gone through, so look at the page before trying again. Passwords, one-time codes and card
  numbers are refused with `reconnect_required`, here and in `sdk.site.submit`: only the person enters those. The message has a link that opens
  the profile's browser for them, so let it pass with `?`.
- A selector must match exactly one element. `host >>> inner` reaches into an open shadow root or a frame of the same origin.
- `evaluate<T>(script, args)` runs JavaScript in the page and reads its result into your type. The script is an expression, such as
  `document.title`, or the body of a function with `return`, which may `await`. Pass values in `args`, never in the text: the script sees them as
  `args`, as in `p.evaluate<str>("return document.querySelector(args.at).textContent", sdk.obj().set("at", "h1"))?`.
- `upload` takes `sdk.browser.stored(file)` or `bytes(name, data)`, and `download_to(selector, save)` puts a file of any size into the
  app's files.
- Pages reach the slot's `hosts` and nothing else, and show only the profile's own site. A step fails with `denied` when the page has left it.
- A page of an earlier run at the same address is used again. Say `fresh: true` to load it anew.
- Several runs can use one profile at once, with a page each. After a pause or a restart of Thews, a page can be gone, and steps in it fail
  with `conflict`. Open it again then.

## Watching a page

A watcher keeps a page open in the background, for each account that is linked to its slot, and starts the `watcher` entry when something
changes there. Linking an account is enough. The person can turn it off, on the app's Automation page.

```blood app
namespace app

pub layer Main: sdk.App needs { sdk.Host } {
    fn manifest() -> sdk.Manifest {
        sdk.Manifest {
            title: "Forum inbox", events: ["message"]
            accounts: [sdk.SlotDef { name: "forum", provider: "forum", hosts: ["https://forum.example.com"], methods: [sdk.auth.browser()], many: true }]
            watchers: [sdk.WatcherDef { name: "inbox", account: "forum", url: "/inbox", selector: "#threads", notifications: true }]
        }
    }
    fn watcher(_name: str, a: sdk.Activity) -> sdk.Json fails { sdk.Error } {
        let last: Option<str> = sdk.kv.get("last/${a.account}")?
        let now = a.open_page().text("#threads li:first-child")?
        if last != .Some(now.clone()) {
            sdk.kv.set("last/${a.account}", now)?
            sdk.publish("message", sdk.obj().set("text", now))?
        }
        sdk.null()
    }
}
```

- It looks for changes in what `selector` matches, notifications that the page makes, successful replies from `response_path`, and
  WebSocket messages at `socket_path`. Both paths are exact.
- `a.events` says what kind of thing happened, never what changed. So compare with what you know. With `a.gap`, something may have
  been missed: look for everything since the last time.
- `a.open_page()` is the watched page, for looking only. Requests to the slot use the account of the watcher.
- One run at a time for each account, at most one a second. A run that fails gets the same changes again, later and later.
- While the person signs in, the watcher rests. Don't act on text just because someone sent it to the person.

## Finding out how a site works

The built-in app `thews` has tools to look at any site: `explore_look` for what is on a page, which requests it makes, where it keeps
credentials and which tools it offers itself, `explore_act` for the same after clicks, and `explore_try`, which finds the simplest way to
repeat a request. An app can offer them for its own profiles too, while you write it:

```blood part
pub fn explore(name: str, input: sdk.Json) -> sdk.Json needs { sdk.Read, sdk.Send } fails { sdk.Error } { sdk.explore.call("forum", name, input)? }
```

`sdk.explore.tools()` are their entries for the manifest. Looking runs at once, and clicking or typing asks the person. Take the tools
out again when your own work.
