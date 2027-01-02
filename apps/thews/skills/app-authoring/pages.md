# Pages

`page.blood` is the app's page. It's a program too: it runs in the browser, shares the app's types, and talks to the app only
through the app's own tools. You write no HTML and no JavaScript. A page has three parts: `Page` is what it remembers, `view` shows
that, and `update` changes it when something in `Msg` happens.

First give the tools that the page uses a name with types. `.def(..)` declares them in the manifest:

```blood app
namespace app

@derive(std.Json, sdk.Schema)
pub struct Link {
    /// Empty for a new one.
    id: str = ""
    url: str
    name: str
}
@derive(std.Json, sdk.Schema) pub struct IdInput { id: str }

pub const LIST: sdk.Tool<sdk.Empty, Vec<Link>> = sdk.Tool { name: "list" }
pub const SAVE: sdk.Tool<Link, Link> = sdk.Tool { name: "save" }
pub const DROP: sdk.Tool<IdInput, sdk.Empty> = sdk.Tool { name: "drop" }

pub layer Main: sdk.App needs { sdk.Host } {
    fn manifest() -> sdk.Manifest {
        sdk.Manifest {
            title: "Links", description: "Keeps web pages worth reading again."
            tools: [LIST.def("Lists links.", .Read), SAVE.def("Saves a new link, or changes the one with this id.", .Write), DROP.def("Removes a link.", .Destructive)]
        }
    }
    fn tool(name: str, input: sdk.Json) -> sdk.Json fails { sdk.Error } {
        match name {
            "list" => sdk.json(list()?),
            "save" => sdk.json(save(input.read()?)?),
            "drop" => {
                sdk.kv.delete("link/${input.read<IdInput>()?.id}")?
                sdk.json(sdk.Empty {})
            },
            _ => fail sdk.no("tool", name),
        }
    }
}
fn list() -> Vec<Link> needs { sdk.Read } fails { sdk.Error } { [e.value.read<Link>()? for e in sdk.kv.list("link/")?] }
fn save(l: Link) -> Link needs { sdk.Read, sdk.Write } fails { sdk.Error } {
    if !l.url.starts_with("https://") { fail sdk.invalid("The address has to start with https://") }
    // An ID that never changes, so that everything else about a link can.
    let kept = Link { id: if l.id == "" { sdk.random()? } else { l.id.clone() }, ..l.clone() }
    sdk.kv.set("link/${kept.id}", kept)?
    kept
}
```

Then the page, for that app:

```blood page
namespace app

/// Every field needs a default. The page starts with those.
@derive(std.Json) pub struct Page { saved: u64 = 0, editing: Option<Link>, dropping: Option<Link> }
@derive(std.Json) pub enum Msg { Save(Link), Saved, Edit(Link), Ask(Link), Drop(str), Close }

impl ui.Page<Msg> for Page {
    fn view(s: Page, mut v: ui.View<Msg>) {
        v.title("Links", "Pages worth keeping.")
        // Another key makes a new, empty form after each saved link.
        v.key("form${s.saved}")
        if s.editing.is_none() { fields(mut v, Link { url: "", name: "" }) }
        v.show(LIST, sdk.Empty {}) { mut v, move links =>
            if links.is_empty() { v.empty("No links yet", "Save the first one above.") }
            v.list { mut v => for l in links { row(mut v, l) } }
        }
        if s.editing is .Some(l) { v.dialog("Change ${l.name}", { => .Close }) { mut v => fields(mut v, l) } }
        if s.dropping is .Some(l) {
            v.dialog("Remove ${l.name}?", { => .Close }) { mut v => v.button("Remove", .Drop(l.id.clone()), look: .Danger) }
        }
    }
    fn update(mut s: Page, move msg: Msg, mut cx: ui.Cx<Msg>) {
        match move msg {
            .Save(l) => {
                // The form has only what it shows, so the ID comes from the link that is being changed.
                if s.editing is .Some(old) { l.id = old.id.clone() }
                cx.call_then(SAVE, l, .Saved)
            }
            .Saved => {
                s.saved += 1
                s.editing = .None
                cx.toast("Saved")
            }
            .Edit(l) => s.editing = .Some(l)
            .Ask(l) => s.dropping = .Some(l)
            .Drop(id) => {
                s.dropping = .None
                cx.call(DROP, IdInput { id })
            }
            .Close => {
                s.editing = .None
                s.dropping = .None
            }
        }
    }
    /// Optional: what the lists show while a call is on its way.
    fn expect(call: ui.Sent, mut d: ui.Data) {
        if call.of(DROP) is .Some(i) { for q in d.shown(LIST) { d.set(LIST, q.input, [l.clone() for l in q.value if l.id != i.id]) } }
    }
}

/// Longer parts are functions of their own.
priv fn fields(mut v: ui.View<Msg>, l: Link) {
    v.form({ (l: Link) -> Msg => .Save(l.clone()) }) { mut v =>
        v.field("name", "Name", value: l.name.clone(), required: true)
        v.field("url", "Address", kind: "url", value: l.url.clone(), required: true)
        if v.failed(SAVE) is .Some(e) { v.error(e.message) }
        v.submit("Save", busy: v.busy(SAVE))
    }
}
priv fn row(mut v: ui.View<Msg>, l: Link) {
    v.key(l.id)
    v.item { mut v =>
        v.link(l.name, l.url)
        v.button("Change", .Edit(l.clone()), look: .Quiet, label: "Change ${l.name}")
        v.button("Remove", .Ask(l.clone()), look: .Quiet, label: "Remove ${l.name}")
    }
}
```

**Reading.** `v.live(TOOL, input)` answers `.Loading`, `.Failed(e)` or `.Ready(x)`, and `v.show(TOOL, input) { mut v, move x => .. }` writes the
first two for you. Only `.Read` tools work. Call it right where you show the answer, as often as you like. The page updates by itself
when the app's keys, tables or files change, also when an agent, a schedule or another tab changed them. For data from outside
the app, ask again by the clock: `v.live(TOOL, input, every: 60)`. In a search, `keep: true` leaves the last result until the new one is there. A page has up to
50 of them at once, and one whose tool asks the person or sleeps fails.

**Changing.** Only `update` can call tools. `cx.call(TOOL, input)` runs one as the person, and `cx.call_then(TOOL, input, .Done)` also
sends you a message once it went through. Then `cx.answer(TOOL)` has the result. In the view, `v.busy(TOOL)` is for the button and `v.failed(TOOL)` for
the error. A failure that the view doesn't ask for is shown in a corner, and so is a call that waits for approval. A page can
only change something after the person has clicked or typed in it.

**Optimistic updates.** `expect` runs for every call that isn't answered yet, on whatever data is newest. What it changed is gone when the
call was refused. `call.temporary()` gives a new thing a name until it has its real ID.

**Also in `update`:** `cx.go("/notes/12")` changes the address and `cx.after("save", 500, .Save)` sends a message later. The same name starts
the wait over. `cx.live(TOOL, input)` is what the page shows now, `cx.refresh()` asks every query again, and `cx.toast(text)` shows a short note.
`fn opened(mut s: Page, path: str, mut cx: ui.Cx<Msg>)` runs when the page opens and when its address changes. In the view, `v.path()` is the address.

| Parts of a page | |
|---|---|
| Text | `title(title, about)`, `header(title, about) { buttons }`, `heading`, `text`, `note`, `pre`, `markdown`, `link(text, "/path" or "https://..")`, `image(src, alt)` |
| Layout | `col { }`, `row { }`, `grid { }`, `card { }`, `list { }` with `item { }`, `table(heads) { }` with `tr { }`, `td(text)` and `cell { }`, `stat(label, value, about)` |
| Signs | `badge(text, .Good)`, `notice(title, text, .Warn)`, `error(text)`, `empty(title, text)`, `loading()`, `progress(label, 0.4)`. Tones are `.Plain`, `.Good`, `.Warn` and `.Bad` |
| To press | `button(text, msg, look: .Primary, busy:, off:, label:)`, `tabs(current, [("id", "Label")]) { id => .Tab(id.clone()) }`, `dialog(title, { => .Close }) { }` |
| Fields in a form | `field(name, label, kind:, value:, hint:, required:, focus:)`, `field_area`, `field_select(name, label, [("value", "Label")])`, `field_check`, `submit(text)`. Names are those of the struct that `form` gives you, and `kind: "number"` arrives as a number |
| Fields on their own | `input(label, value) { t => .Title(t.clone()) }`, `area`, `select(label, value, options) { }`, `checkbox(label, on) { on => .On(on) }`, `search(value, placeholder) { }`, `files(label, accept: "image/*") { all => .Files(all.clone()) }` |
| Charts | `bars(label, [("Mon", 3.0)])` and `line(label, points)` |
| Anything else | `block(tag, attrs) { }`, `el(tag, text, attrs)`, `attr`, `on("click", msg)`, `on_event("drop") { e => .. }`, `on_key("Control+k", msg)` |

Take `tabs` for the main views and `select` for sorting and smaller filters. A chart shows its label above it.

Before each row of a list, `v.key(id)` says which one it is, so that it keeps its place, its focus and what was typed in it.

**Looks.** Pages look like the dashboard, follow the light or dark setting and fit a phone without any work. Rules of your own go into
`page.css`, with colors such as `var(--fg)`, `var(--mfg)`, `var(--border)`, `var(--accent)` and `var(--bad)`. Pictures go into `assets/`: `.svg`
files, and others as Base64 text in `photo.png.base64`. Show them with `v.image("assets/photo.png", "..")`, and a file that the app keeps with
`v.image("files/$name", "..")`. Nothing can be loaded from other sites.

**Mistakes that the compiler words oddly:** in `v.show`, the second name needs `move`. A closure that makes a message from a borrowed text
needs `.clone()`. In `expect`, use loops and lists instead of closures inside closures. A `form`'s closure names its type: `{ (l: Link) -> Msg => .. }`. A helper
for any page's messages says `fn sure<M: std.Storable>(mut v: ui.View<M>, ..)`.

## Look at it

`thews.apps_look` opens the page of a deployed app and returns a picture, its text and what can be used in it. Look at each page that you made or
changed, empty and with data, and at each dialog. It takes a second. Steps name things as the page shows them:

```json
{"slug":"links","steps":[
  {"do":"Fill","on":"Name","value":"Blood"},
  {"do":"Fill","on":"Address","value":"https://blood-lang.org"},
  {"do":"Click","on":"Save"},
  {"do":"Click","on":"Remove Blood"}
]}
```

- `stopped` says which step didn't work and why, and the picture is the page as it was then. `problem` is what the page says when its code broke.
- Each look opens the page anew, so do in one look what belongs together. `nth` says which one when several have the same name.
- What you do there is real. It calls the app's tools on its real data, as you and by the same rules, so a tool that asks the person asks them here too.
- With `"phone":true` you see it as on a phone. `"picture":false` is enough to read the text.

A page is part of the app: agents see it in their chat when their program can show it, with the tool `links_page`.
