# Writing apps

An app is Blood source that Thews compiles to WebAssembly. It can't open files, sockets or processes. It reaches the
outside only through `sdk`, and the host checks and records every operation.

This file is what every app needs. Read one of these when you get to it:

| File | About |
|---|---|
| `storage.md` | Keys, SQL and migrations, files, the cache |
| `accounts.md` | HTTP requests and paging, signing in with keys and OAuth, WebSockets, the app's settings |
| `libraries.md` | Dates and time zones, HTML, CSV and Excel, mail, money, regular expressions, XML, PDF, ZIP |
| `pages.md` | A page for people |
| `background.md` | Schedules, webhooks, workflows, events |
| `websites.md` | Reading sites, forms, a browser, watching a page |
| `imports.md` | Apps made from an MCP server, OpenAPI or GraphQL, and starting programs |
| `api.md`, then `api/sdk.http.md` | The name of every function, and the exact signatures of a namespace. Look there instead of guessing |
| `language.md` | Blood itself, when the short part below isn't enough |

## Files

| File | |
|---|---|
| `app.blood` | Required. `namespace app` with `pub layer Main` |
| `other.blood`, `lib/more.blood` | More code, also in `namespace app`. Files see each other without imports |
| `page.blood`, `page.css`, `assets/` | [The app's page](pages.md) |
| `app_tests.blood` | Tests. Builds skip files that end in `_tests.blood` |
| `migrations/0001_name.sql` | [The app's tables](storage.md) |
| `skills/name/SKILL.md` | [Instructions for agents](#skills-and-an-icon) |
| `icon.svg`, `icon-dark.svg` | The app's picture |

Names use lowercase letters, digits, `-` and `_`. An app has at most 64 files, 256 KiB each and 1 MiB together. There's no
`package.blood`: C code and system capabilities aren't available, and [the libraries](libraries.md) are there without one.

## A small app

```blood app
namespace app

@derive(std.Json, sdk.Schema)
pub struct GreetInput {
    /// Who to greet.
    name: str
    times: u64 = 1
}
@derive(std.Json, sdk.Schema)
pub struct Greeting { text: str, count: u64 }

pub layer Main: sdk.App needs { sdk.Host } {
    fn manifest() -> sdk.Manifest {
        sdk.Manifest {
            // The first thing agents see of the app: what it's for, and what they have to know before they use it.
            title: "Greeter", description: "Greets people and counts how often.",
            tools: [
                sdk.tool<GreetInput, Greeting>("greet", "Greets someone.", .Write),
                sdk.tool<sdk.Empty, u64>("count", "Says how many greetings there were.", .Read)
            ]
        }
    }
    fn tool(name: str, input: sdk.Json) -> sdk.Json fails { sdk.Error } {
        match name {
            "greet" => sdk.json(greet(input.read()?)?),
            "count" => sdk.json(count()?),
            _ => fail sdk.no("tool", name),
        }
    }
}

pub fn count() -> u64 needs { sdk.Read } fails { sdk.Error } { sdk.kv.get<u64>("count")? ?? 0 }
pub fn greet(i: GreetInput) -> Greeting needs { sdk.Read, sdk.Write } fails { sdk.Error } {
    if i.name == "" { fail sdk.invalid("Who should be greeted?") }
    let total = count()? + i.times
    sdk.kv.set("count", total)?
    Greeting { text: "Hello ${i.name}", count: total }
}
```

`Main` implements `sdk.App`. Only `manifest` is required, and it can't use operations. Add the entries you need:

| Entry | Runs when | Declare it in the manifest with |
|---|---|---|
| `tool(name, input: sdk.Json) -> sdk.Json` | someone calls a tool | `tools` |
| `approval(name, input: sdk.Json) -> sdk.Decision` | before a tool that lets its input decide | `approval: .Input` on the tool |
| `schedule(name, input: sdk.Json) -> sdk.Json` | a schedule is due | `schedules` |
| `workflow(name, input: sdk.Json) -> sdk.Json` | `sdk.start_workflow` was called | `workflows` |
| `webhook(name, req: sdk.WebhookRequest) -> sdk.Answer` | a delivery arrives | `webhooks` |
| `register(webhook, r: sdk.Registration) -> sdk.Json`, `unregister(webhook, r)` | an account is linked or unlinked | `account:` on the webhook |
| `setting(name)` | the person checks a setting | `check: true` on the setting |
| `watcher(name, activity: sdk.Activity) -> sdk.Json` | a watched page changes | `watchers` |
| `event(name, event: sdk.Event) -> sdk.Json` | a subscribed app publishes | `subscriptions` |
| `check(slot, account) -> str` | an account is connected or checked | `check: sdk.own_check()` on the slot |

All of them say `fails { sdk.Error }`. Keep `Main` to dispatching, and put the work in functions.

## Blood in short

- Files in `namespace app` see each other. There are no imports: names are written in full, such as `sdk.kv.get` and `std.text.join(parts, ", ")`.
- `let x: u64 = 0` can be changed: `x += 1`. There is no `let mut`. A bare number needs a type from somewhere: `2u64`.
- Text: `"Hi $name, ${n + 1} left"`, `$$` is a dollar sign, and `r#"..."#` is for text with quotes in it. There is no `+` for text. `s.push(t)` appends.
- Text: `s.lower()`, `s.trim()`, `s.contains("x")`, `s.starts_with("x")`, `s.split(",")`, `s.lines()`, `s.replace("a", "b")`, `s.len()` in bytes, `sdk.cut(s, 200)` for the start of a
  long one. A number out of text: `std.num.parse_u64(s) ?? 0`, or `parse_i64` and `parse_f64`.
- `for x in xs { .. }`, `for i in 0..xs.len() { .. }`, `while c { .. }`, `[x.name.clone() for x in xs if x.open]`. `if` and `match` are expressions.
- The last expression is the result. `return x` leaves early.
- `.Some(x)` and `.None`: `if v is .Some(x) { .. }`, `let .Some(x) = v else { .. }`, `v ?? fallback`.
- `?` passes a failure on. `f() ?? x` replaces one. `f() catch { sdk.Error { code, message } => .. }` handles one. `try f()` makes it a value, `.Ok(x)` or `.Err(e)`.
- **What you didn't make is borrowed:** a parameter, `x` in `for x in xs`, a field such as `x.name` or `f()?.name`, and `x.name ?? ""`. To return it, push it to a list or put it in a
  struct, clone it: `out.push(Item { name: x.name.clone() })`. Numbers and `bool` need no clone. `fn f(move x: T)` takes a value, and `mut x` changes the caller's.
- A list with elements in it is an array until it has a type: `let xs: Vec<str> = ["a"]`.
- A closure is `{ x => x.id }` or `{ (a, b) => .. }`. It can be passed on, not stored.
- `x.sort_by { a, b => a.due.cmp(b.due) }`, `xs.any({ x => x.done })`. In `if`, `while` and `for`, put a closure in parentheses.
- Comments are `//`, and `///` is documentation.

## Tools

`sdk.tool<Input, Output>(name, description, effect)` takes its JSON Schemas from the types. Derive both `std.Json` and
`sdk.Schema`, also for the structs inside. `///` comments on fields become descriptions. A field is required unless it has
a default or is an `Option`. Unknown fields are refused. Schemas cover structs, enums without payloads, `str`, `bool`,
numbers, `Vec`, `Option`, `Map<str, T>` and `sdk.Json` for anything. Don't rename fields with `@std.Json(..)`, since the
schema wouldn't know. For a word that Blood keeps for itself, such as `type`, take another name, such as `kind`. Use `sdk.Empty` for tools without input.

The effect is a promise that is checked twice.

| Effect | For | The function needs |
|---|---|---|
| `.Read` | looking | `sdk.Read` |
| `.Write` | adding and changing | also `sdk.Write` for the app's own data, `sdk.Send` for requests to others |
| `.Destructive` | what can't be undone | the same |

Declare the least a function needs. A function that says `needs { sdk.Read }` doesn't compile if it calls `sdk.kv.set`.
`needs { sdk.Host }` means all three. The host checks again while the tool runs, and answers `denied` when a `.Read` tool
tries to change something.

Some APIs search with POST, and some MCP tools only read. The host can't tell, so such a tool says so and is shown as "may
change things":

```blood part
@derive(std.Json, sdk.Schema) pub struct SearchInput { query: str }
@derive(std.Json) struct Hits { titles: Vec<str> }

pub fn search_tool() -> sdk.ToolDef {
    sdk.tool<SearchInput, Vec<str>>("search", "Searches articles.", .Read, unchecked: true)
}
pub fn search(i: SearchInput) -> Vec<str> needs { sdk.Send } fails { sdk.Error } {
    let hits: Hits = sdk.http.send_json("POST", "https://api.example.com/search", i)?
    hits.titles.clone()
}
```

A tool runs without asking, unless it says otherwise. `approval: .Always` asks a person before each call. `approval: .Input` lets
the app decide by looking at the input: it answers `.Approve`, `.Ask` or `.Deny` in its `approval` entry. The owner can ask for more
in the dashboard, never for less. `title:` sets a display name.

```blood app
namespace app

@derive(std.Json, sdk.Schema)
pub struct PayInput { to: str, amount: u64 }

pub layer Main: sdk.App needs { sdk.Host } {
    fn manifest() -> sdk.Manifest {
        sdk.Manifest { title: "Till", tools: [sdk.tool<PayInput, u64>("pay", "Pays someone.", .Write, approval: .Input)] }
    }
    fn approval(name: str, input: sdk.Json) -> sdk.Decision fails { sdk.Error } {
        if name != "pay" { fail sdk.no("approval rule", name) }
        may_pay(input.read()?)
    }
    fn tool(name: str, input: sdk.Json) -> sdk.Json fails { sdk.Error } {
        if name != "pay" { fail sdk.no("tool", name) }
        let i: PayInput = input.read()?
        sdk.kv.set("paid/${i.to}", i.amount)?
        sdk.json(i.amount)
    }
}
pub fn may_pay(i: PayInput) -> sdk.Decision { if i.amount <= 20 { .Approve } else if i.amount <= 1000 { .Ask } else { .Deny } }
```

The entry sees only the tool's name and input. It can't use `sdk`, and if it fails, the tool doesn't run. Ask for what can't be
taken back, costs money or speaks to other people. A question for every small change teaches people to say yes without looking.

## Errors

Every operation fails with `sdk.Error { code, message }`. `?` passes it on. Make your own with `sdk.invalid(..)`,
`sdk.not_found(..)` or `sdk.error(code, message)`. Codes are `not_found`, `invalid`, `denied`, `conflict`, `busy`,
`unsupported`, `upstream`, `limit`, `outcome_unknown`, `account_required`, `reconnect_required`, `setting_required`, `failed` (a program's exit code) and `internal`. The caller
sees the message, so say what to do next.

```blood part
pub fn first_title() -> str needs { sdk.Read } fails { sdk.Error } {
    // A default for a value that's missing.
    let draft = sdk.kv.get<str>("draft")? ?? "Untitled"
    // Handling one failure and passing on the rest.
    let r = try sdk.http.get_json<sdk.Json>("https://api.example.com/latest")
    if r is .Err(e) {
        if e.code != "not_found" { fail e.clone() }
        return draft
    }
    let .Ok(latest) = r else { return draft }
    latest.get("title").as_str()?
}
```

A failed `assert`, an index out of range or an overflow stops the run. The error names the function it happened in.

## JSON

`sdk.json(x)` turns any `@derive(std.Json)` value, number, text or `Vec` into `sdk.Json`, and `j.read<T>()?` turns it back.
For data without a type, `get`, `at` and `items` never fail and give null for what isn't there.

```blood part
pub fn shapes() -> str fails { sdk.Error } {
    let a = sdk.obj().set("title", "Hi").set("count", 2u64)
    let b = sdk.raw(r#"{"tags":["x","y"]}"#)?
    let list = sdk.list([a.clone(), b.clone()])
    assert list.at(0).get("count").as_u64()? == 2
    let names = ""
    for t in b.get("tags").items() { names.push(t.as_str()?) }
    names
}
```

## Operations

Each function fails with `sdk.Error`. `R`, `S` and `W` stand for `sdk.Read`, `sdk.Send` and `sdk.Write`.

| | | |
|---|---|---|
| `sdk.kv.get<T>(key) -> Option<T>` | R | |
| `sdk.kv.list(prefix, limit, after) -> Vec<Entry>` | R | In key order, up to 1000. `e.key`, `e.value.read<T>()?`. Go on with the last key as `after` until none come |
| `sdk.kv.set(key, value)`, `sdk.kv.delete(key)` | W | Two runs that read, count up and write at the same time lose one. Count in SQL: `set n = n + 1` |
| `sdk.sql.query<Row>(sql, params) -> Vec<Row>` | R | Also `one` for the first row, and `has_table(name)` |
| `sdk.sql.exec(sql, params) -> u64` | W | The number of changed rows |
| `sdk.sql.insert(sql, params) -> i64` | W | The new row's ID |
| `sdk.sql.returning<Row>(sql, params) -> Vec<Row>` | W | For a statement that ends in `returning ..` |
| `sdk.sql.batch([..]) -> Vec<Done>` | W | Several statements, all or none |
| `sdk.files.info(name)`, `list(prefix, limit, after)`, `read(name, offset, length)`, `text(name)` | R | File `storage.md` |
| `sdk.files.put(name, data, type)`, `append`, `copy`, `rename`, `delete` | W | |
| `sdk.cache.through(key, fresh_ms, options) { .. }`, `get`, `set`, `delete` | R | File `storage.md` |
| `sdk.http.get(url, slot: ..)`, `get_json<T>` | R | |
| `sdk.http.get_all(urls, slot: ..)` | R | Up to 50, 6 at a time, each with its own answer or error |
| `sdk.http.fetch(sdk.http.Request { .. })`, `send_json`, `all([..])` | S | Any method |
| `sdk.http.download(url, name, slot: ..)` | W | Into a file, past the app |
| `sdk.socket.open(url, slot: ..) -> Socket`, `s.send(text)`, `send_json`, `send_bytes` | S | File `accounts.md` |
| `s.receive(wait_ms) -> Option<Message>`, `s.close()` | R | |
| `sdk.accounts(slot) -> Vec<Account>` | R | |
| `sdk.site.get(slot, url) -> Page` | R | An empty slot reads any public page. Also `get_json<T>` and `storage(slot, key)` |
| `sdk.site.submit(slot, url, form, fields)`, `sdk.site.fetch(request)` | S | `form` is a form's name, or its number from 0. It has to say which when a page has several |
| `sdk.browser.open(slot, url) -> Page`, and what looks or waits in it | R | File `websites.md` |
| `p.click(selector)`, `fill`, `press`, `select`, `evaluate`, `upload`, `download` and so on | S | |
| `sdk.explore.call(slot, name, input)` | S | Tools to find out how a site works |
| `sdk.mcp.list(url, slot, account)` | R | |
| `sdk.mcp.call(url, tool, input, slot, account)` | S | |
| `sdk.graphql.send(url, query, variables, slot: ..)` | S | Fails with what the endpoint says is wrong |
| `sdk.program.run(command, args, ..)`, `sdk.program.start(command, args, ..)` | S | File `imports.md` |
| `sdk.call(path, input)`, `sdk.call_all([(path, input), ..])`, `sdk.tools.search(query)`, `sdk.tools.describe(path)` | R | Tools of apps in the manifest's `calls` |
| `sdk.ask<T>(title, detail) -> T` | R | A form for the owner |
| `sdk.publish(name, payload)`, `sdk.start_workflow(name, input)` | W | |
| `sdk.workflows.start(name, input, key)`, `stop(run)` | W | Also `get(run)` and `list(name)`, which are R. File `background.md` |
| `sdk.step(name, retry) { try .. }?` | R | Tries again after an error that may pass |
| `sdk.settings.get<T>(name)`, `find<T>`, `sign(name, text)` | R | File `accounts.md` |
| `sdk.mcp.local(command, args)`, then `.list()?`, `.call(tool, input)?` | S | An MCP server on this computer |
| `sdk.sleep(ms)`, `sdk.sleep_until(time)`, `sdk.now()`, `sdk.random(bytes)`, `sdk.log(text)` | R | |
| `sdk.time.zone(name) -> Zone` | R | Dates and times in a place: file `libraries.md` |
| `sdk.capabilities()`, `sdk.can(name)` | R | |

A run can stop at any operation and continue later, even after a restart: the host starts the app again and repeats its
answers. So time and randomness come only from `sdk.now` and `sdk.random`, and nothing survives between runs except what
you store.

## Other apps

List the slugs of the apps you use in the manifest: `calls: ["notes"]`. `sdk.call` and `sdk.tools` reach those and the app's
own tools, and answer `denied` for the rest. The list counts for every run, also ones that a schedule or the owner starts.
What the caller may see counts on top, and so do the other app's approval rules.

```blood app
namespace app

pub layer Main: sdk.App needs { sdk.Host } {
    fn manifest() -> sdk.Manifest {
        sdk.Manifest { title: "Digest", calls: ["notes"], tools: [sdk.tool<sdk.Empty, u64>("open", "Counts to-do notes.", .Read)] }
    }
    fn tool(name: str, _input: sdk.Json) -> sdk.Json fails { sdk.Error } {
        match name { "open" => sdk.json(open()?), _ => fail sdk.no("tool", name) }
    }
}
fn open() -> u64 needs { sdk.Read } fails { sdk.Error } { sdk.call("notes.find", sdk.obj().set("query", "todo"))?.items().len() }
```

## Deploying

A version is live as soon as it's built, whoever deployed it. Schedules, and webhooks that don't register themselves, start off. An
account or a secret setting stays with the hosts it was entered for: when a version names other hosts or sign-in methods, the owner
connects or enters it again.

## Skills and an icon

A skill tells agents what the app is for and how to use it well. It's a folder in the [Agent Skills](https://agentskills.io) format:
`skills/name/SKILL.md`, and beside it up to 40 text files such as `examples.md` or `data/fields.json`. Agents see their names and read them one by one, so keep
`SKILL.md` short and say when to read which. It starts with front matter, where `name` is the folder's name:

```text
---
name: triage
description: How to sort and answer new issues.
---
```

A skill is optional, and agents see it only when they open it. The first 240 characters of the manifest's `description` are in the app's own
tool, which they see before the first call. So put there what they must know, or "Read its `triage` skill first."

An app shows the logo of the first site it signs in to, in the dashboard and in MCP clients. To show another one, set `icon` in the manifest
to the site's name, such as `icon: "notion.so"`. Don't draw logos.

For an app that isn't about a site, `icon.svg` is its own picture and `icon-dark.svg` the one for dark screens. For a PNG, set `icon` to
`data:image/png;base64,..`. Up to 64 KB each. It's only ever shown as a picture, so scripts and links in it do nothing.

## Common compiler errors

| Message | Fix |
|---|---|
| `cannot move out of read parameter` | Parameters are borrowed. Add `.clone()` where you keep the value |
| `this argument is view`, `borrowed view`, `view_escapes` | The same, for something out of a loop or a field: `x.name.clone()` |
| `raises std.NotFound, which is not handled` | `text.find(..)` and `map.get(..)` fail when nothing is there: `text.find("/") ?? 0`, `map.lookup(k)` for an `Option` |
| `this call needs sdk.Write` | Add it to `needs { .. }`. If the tool is `.Read`, it probably shouldn't call that |
| `no impl of sdk.Schema for ..` | Add `sdk.Schema` to the struct's `@derive`, also for structs inside it |
| `untyped_literal` | Write `1u64` |
| `expected std.Vec<..>, found [..; 3]` | Give the variable a type: `let xs: Vec<str> = [..]` |
| `outside the range its parameter allows` | A number such as a schedule's interval is too small or too large |
| `does not declare capability` | Apps can't use Blood's own system calls. Use an `sdk` operation, such as `sdk.program.run` |

## Limits

A run may compute as long as it wants, until someone stops it, and use up to 4 GB of memory. What
passes through it, such as the body of a request or a part of a file, has up to 24 MB. A stored file can be sent and saved up to 1 GB. A
request gets 5 minutes, or an hour with a file. A tool's result has up to 8 MB and its input 256 KB, a key-value entry 2 MB, and the
rows of one query 16 MB. A run can have a million operations, and each step of a build gets 5 minutes.
