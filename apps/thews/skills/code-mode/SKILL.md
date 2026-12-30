---
name: code-mode
description: Write Blood programs for execute. The shape of a program, calling tools and reading their JSON, handling failures, approvals and replay, and limits.
---

# Code mode

`execute` compiles and runs one Blood program over the tools you can see. Use it when
one result feeds another call, for loops, and to return a small answer from large
results. For a few independent calls, `call` is quicker.

## A program

Write a function named `run`. It returns JSON. For a few lines, the body alone will do: end it with an `sdk.Json`.

```blood
fn run() -> sdk.Json needs { sdk.Host } fails { sdk.Error } {
    let found = sdk.call("notes.search", sdk.obj().set("text", "milk"))?
    let titles: Vec<str> = []
    for note in found.items() {
        if !note.get("done").is_null() { titles.push(note.get("title").as_str()?) }
    }
    sdk.json(titles)
}
```

Helper functions and structs can stand beside `run`. A program has no network, files,
clock or environment of its own. `sdk` is its only way out.

## Call tools and read results

- `sdk.call(path, input)` takes the same path as `call`. Build the input with
  `sdk.obj().set("text", "milk").set("n", 2u64)`, or pass any `@derive(std.Json)` struct.
- `sdk.tools.search(query)` and `sdk.tools.describe(path)` find tools from inside a program.
- `j.get("a").get("b")` and `j.at(0)` give null when something is missing. `j.items()` lists an array.
- `j.as_str()?`, `as_u64()?`, `as_i64()?`, `as_f64()?` and `as_bool()?` read plain values. `j.read<T>()?` reads a
  `@derive(std.Json)` struct, which is the shortest way through a known shape:

```blood
@derive(std.Json)
struct Note { id: str, title: str = "", done: bool = false }

fn run() -> sdk.Json needs { sdk.Host } fails { sdk.Error } {
    let notes = sdk.call("notes.list", sdk.obj())?.read<Vec<Note>>()?
    let open: u64 = 0
    for n in notes { if !n.done { open += 1 } }
    sdk.obj().set("open", open).set("all", notes.len())
}
```

A tool of an imported MCP server gives what the server sent: `structuredContent` when there is some, and otherwise `content`, often with JSON as its text:

```blood
let r = sdk.call("tracker.list_issues", sdk.obj())?
let data = if r.get("structuredContent").is_null() { sdk.raw(r.get("content").at(0).get("text").as_str()?)? } else { r.get("structuredContent") }
```

Calls that don't need each other go out at the same time, 16 at once. One that fails doesn't stop the others:

```blood
let repos: Vec<str> = ["astral-sh/uv", "denoland/deno"]
let out: Vec<sdk.Json> = []
let i: u64 = 0
for r in sdk.call_all([("wiki.about", sdk.obj().set("repo", x)) for x in repos])? {
    let one = sdk.obj().set("repo", repos[i])
    out.push(match r { .Ok(v) => one.set("about", sdk.cut(v.get("text").as_str() ?? "", 200)), .Err(e) => one.set("error", e.message) })
    i += 1
}
```

One from an OpenAPI document gives the answer itself, and one from GraphQL the field.

Look at the output schema with `describe` before writing the struct. Fields it doesn't name
are ignored, and a field with a default may be missing.

## Blood in brief

- `let x: u64 = 0` can be changed: `x += 1`. Write the type when the value is a bare number.
- Text: `"Hi $name, ${n + 1} left"`. There is no `+` for text. `s.push(t)` appends.
- Text: `s.lower()`, `s.trim()`, `s.contains("x")`, `s.starts_with("x")`, `s.split(",")`, `s.lines()`, `s.replace("a", "b")`, `s.len()` in bytes, `sdk.cut(s, 200)` for the start of a
  long one. A number out of text: `std.num.parse_u64(s) ?? 0`, or `parse_i64` and `parse_f64`.
- `for x in xs { .. }`, `for i in 0..xs.len() { .. }`, `while c { .. }`. `if` and `match` are expressions.
- The last expression is the result. `return x` leaves early.
- `.Some(x)`, `.None`: `if v is .Some(x) { .. }`, `v ?? fallback`.
- What you didn't make is borrowed: `x` in `for x in xs`, and a field such as `x.name`. Write `x.name.clone()` to keep or return it.
- A list with elements needs a type to be a `Vec`: `let xs: Vec<str> = ["a"]`.
- There are no imports. Names are `sdk.call`, `std.text.join(parts, ", ")`, `std.num.parse_u64(s)`.

A compile error comes back with its line and often a hint. Fix it and run again:
nothing has happened yet.

## Reading what happened

`toolCalls` lists every call in order with its outcome: `success`, `failure`, `interrupted` or `awaiting-approval`. `logs`
has what the program wrote with `sdk.log(..)`. Both are there after a failure too, so you can see what was already done.

## Failures

`?` ends the program with the tool's error. To carry on instead, catch it:

```blood
fn title_of(id: str) -> str needs { sdk.Host } {
    let note = sdk.call("notes.get", sdk.obj().set("id", id)) catch { sdk.Error { code, message } =>
        return "$id: $code, $message"
    }
    note.get("title").as_str() ?? "untitled"
}
```

Changes made before a failure stay. When you run a corrected program, skip what's already done.

## Approvals

A tool in a program follows the same rules as in `call`. When one needs approval the whole
program pauses, and `execute` returns `approval-required` with a `run`. Get the person's answer as the result's
`instructions` say, then call `resume` with that run. The program continues after the tool. A refusal is an
error with the code `denied` in the program.

Thews pauses a program by stopping it, and continues it by running it again with the recorded
answers to everything it already did. So nothing happens twice, and the program needs no care from
you. It's also why you must never send the program again yourself: that would be a new run.

Do reads first and changes last, so the person sees a request with its final values.

## Pictures, sounds and files

You see a picture, hear a sound and get a file when the program returns one of these, at any depth. Never return, read or
describe Base64 as text.

- `{"type":"image","mimeType":..,"data":..}` and the same with `audio`, as MCP servers send them
- `{"type":"resource","resource":{"uri":"file:///report.pdf","mimeType":..,"blob":..}}` for a file
- what an app's screenshot or download gives: `{"mimeType":..,"base64":..}` and `{"name":..,"type":..,"base64":..}`

The JSON then has a `contentIndex` in that place, which counts the blocks after the text.

## Limits

- 65536 bytes of source.
- `execute` and `resume` answer within 50 seconds. After that the run goes on, and the status is `running`.
- A result comes back whole up to 500000 bytes, and in parts after that, read with `resume`. It fills your context all the
  same, so return the fields, count or page you need.
- If your client gives up on `execute`, the program is stopped. `runs` stops one by hand.
- For work that should outlive the conversation or run on a schedule, build an app with a workflow.
