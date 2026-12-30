---
name: sites
description: Make an app for a website that has no MCP server and no API. Explore it in a browser profile, find the requests it makes, and build on the simplest one that works, with a real browser only as the last way.
---

# Websites

The browser is for finding out how a site works. The finished tool should need as little of it as possible: a direct request takes half a
second and works on every computer, a page in a browser takes seconds and can be blocked.

## The order

Look for an official MCP server and an official API first, as `app-authoring` says. When there is neither, explore the site and use
the first of these that does the job:

1. **The page's own tools (WebMCP)**, if the site offers some. `explore_look` lists them under `tools`. They need an open page.
2. **The request itself, with nothing else.** `sdk.http.get(url)` or `sdk.http.fetch` without a slot: no cookies, no profile, no browser.
3. **The same request with the person's session.** `sdk.site.fetch` and `sdk.site.get` with a slot. Still no browser.
4. **The same request from inside the page.** `sdk.browser.open`, then `p.fetch(..)`.
5. **Clicks and typing** in the page: `p.click`, `p.fill`, `p.response_to`.

**Before a finished tool uses `sdk.browser`, say to the person which requests you tried and why each one failed.** That a site needs a
sign-in, or that the person said "browser", isn't a reason: they mean how you find things out, unless they say that the tool itself
has to run in one.

## Explore

The `thews` app has tools for this, so you need no app of your own yet:

1. **Look.** `thews.explore_look` with `{"url":"https://shop.example/orders"}`. The first look at a site makes an empty browser
   profile for it, and `profile` in the answer is its ID. You get what is on the page, the requests that it made and its own tools.
2. **Sign in, if the site wants it.** `thews.accounts_connect` with `{"app":"thews","slot":"site","account":"<profile>"}` returns a link.
   Give it to the person: they sign in there, in a live view of that profile. `thews.accounts_status` says when they're done. The
   browser stays open for a while after that, so go on right away with the same `profile`.
3. **Find the request.** Under `network` is each request that carries data, with what it sent and a shortened reply:
   - **Nothing useful there?** A page that the server builds has its data in the HTML and asks for nothing. The request often shows up
     only when you move on inside the site: open the next page, another day or a filter, with a step that clicks. A link's address
     may be enough as `Goto`.
   - **GraphQL.** Many sites send only the name and a hash of a stored query, as in `/graphql?operationName=List&extensions={..sha256Hash..}`.
     Such a request works like any other. Copy the address with its hash, and change the `variables`. The hash can change when the site does,
     so a tool that gets `PersistedQueryNotFound` should say that it needs an update.
   - `credentials` names where the site keeps a token that it sends along: a cookie, a `localStorage` key or the reply that brought it.
     Cookies go along by themselves. Read a `localStorage` key with `sdk.site.storage(slot, key)` and send it as the header that the site's own request has.
     `websites.md` of `app-authoring` shows how. `explore_try` leaves such headers out, so when it finds no way, try this before a browser.
   - `hosts` are all that answered. An app's slot has to name those that its pages can't do without. Leave out ads and analytics.
4. **Try it.** `thews.explore_try` with the request's `url`, `method`, `headers` and `body`, the `page` that made it, and `expect`: a text that
   only the right answer has, such as a title from the page. It tries 2, 3 and 4 of the order above and stops at the first that works.
   `next` says what to write. It only repeats what reads: GET, and POST with the text of a GraphQL query.
5. **Build the app** on that way. If it needs the session, give its slot the site's origin and hand it the same profile with
   `thews.accounts_link`, so the person doesn't sign in twice.

To see what steps do without reading the whole page again, pass `"see":"Changes"`: `changes` says which elements each step added and removed, and
which text is new.

When a step fails, `stopped` says which one and why, and the rest is the page as it was then. The message names what is in the way or
the closest elements, so correct that step and go on. After `outcome_unknown` it may have worked, so check the page first.

`explore_act` clicks and types on the live site. Never send, buy, post or delete something to learn a request. For a tool that changes
something, read the site's code or a request that the person makes themselves, and let the first real call ask them.

## Check what works here

`thews.capabilities` lists each capability with its `path`, `browser-free` or `browser`, its `state` and a note.
In an app, `sdk.can("browser")` answers for one:

```blood
if !sdk.can("browser")? { fail sdk.error("unsupported", "This needs a browser, which is turned off on this computer.") }
```

Don't put off the whole app because one tool needs a browser.

## Sign in

Declare a slot with the `browser` method and the site's origin in `hosts`. That's a browser profile: one person's session on
one site. The person signs in themselves, in the dashboard, which shows them the site live. It opens at the site's home page, and a
slot can't name another one: say in the method's `guide` where to go from there. Never ask for their password, and never
fill it in.

A second account on the same site is a second profile: `explore_look` with `profile: "new"` makes an empty one, or the person adds it.
Give the slot `many: true` and link both.

If a page looks signed out, let the tool fail with a message that says so. Then get a link with `thews.accounts_connect` and the app, slot and
account, and give it to the person: it opens the browser at once, and they sign in. Don't retry in a loop.

## Without a browser

`sdk.site.get(slot, url)` returns the page's `text`, `links`, `forms` and `nodes`, each node with its role, name and
selector.

```blood
let page = sdk.site.get("shop", "https://shop.example/orders")?
for link in page.links { if link.text.contains("Invoice") { sdk.log(link.url)? } }
```

`needs_js: true` means the page is mostly built by scripts, and `js_reason` says why. The content is then often in a JSON
response. Look for it before you open a page in the browser, as above. Then call the endpoint with `sdk.site.fetch(sdk.http.Request { slot: "shop", url: ".." })` and read its JSON.

`sdk.site.submit(slot, url, form, fields)` loads the page, keeps the form's hidden fields such as its CSRF token, fills in
yours and returns the page it leads to. Check that page: a site often answers an error with status 200.

A form that sends, buys or deletes belongs in a tool marked `.Destructive` with `approval: .Always`, so the person is asked first. The effect alone doesn't ask.

## With the browser

A page stays open until the run ends, and your code decides after each step what comes next:

```blood
let p = sdk.browser.open("shop", "/cart")?
p.wait("#total")?
let reply = p.response_to(sdk.browser.Match { path: "/api/cart" }) { try p.click("button.refresh") }?
if reply.json<sdk.Json>()?.get("items").items().is_empty() { return "The cart is empty" }
p.text("#total")?
```

Wait for an element or a reply, not for time. If you can't tell elements apart, `screenshot(marks: true)` numbers them and says which
selector each number stands for. Prefer `snapshot` to `screenshot`, which costs much more to read. It has the first 256 letters of each text; `p.text()` has all of it. The site's own tools are
`p.tools()?`, then `p.call_tool(name, input)?`.

`p.evaluate<T>(script, args)` runs JavaScript in the page. `script` is an expression, such as `document.title`, or a function's body with
`return`, which may use `await`. `args` arrives as `args`: `p.evaluate<str>("return document.querySelector(args.at).textContent", sdk.obj().set("at", "h1"))?`.

For new messages and the like, declare a watcher. It keeps the page open and starts your app when something changes there. The file
`websites.md` of `app-authoring` has an example.

## Be a good guest

Use only the person's own access. Keep to a few requests at a time, stop on a 429, and don't work around a CAPTCHA or a
block. The person can solve one for you while your page stays open. Ask, and go on when they answer:

```blood
let _ = sdk.ask<Done>("Please solve the check on shop.example", "Then send this.")?
```

`Done` is any small form of yours, such as one optional note. The question has a button that opens your page for the person. The same works
for a code from their phone. Look at the page again afterwards.

The person can also open the profile at any time, next to your run. While they do something in your page, your steps wait.
