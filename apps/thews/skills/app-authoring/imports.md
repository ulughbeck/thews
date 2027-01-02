# Imported tools and programs

## Imported tools

Thews writes an app for an MCP server, an OpenAPI or Swagger document, or a GraphQL endpoint. `tools.blood` has the list, one line for each
tool, and is written again when the person refreshes the tools. `app.blood` is yours and stays: change a tool in `adjusted`, or put
your own next to the imported ones.

```blood app
namespace app

const SERVER: str = "https://example.com/mcp"

@derive(std.Json, sdk.Schema)
pub struct Count { notes: u64 }

pub layer Main: sdk.App needs { sdk.Host } {
    fn manifest() -> sdk.Manifest {
        let all = [adjusted(t) for t in sdk.imported.tools(table())]
        all.push(sdk.tool<sdk.Empty, Count>("count", "Counts the notes.", .Read, unchecked: true))
        sdk.Manifest { title: "Notes", tools: all }
    }
    fn tool(name: str, input: sdk.Json) -> sdk.Json fails { sdk.Error } {
        match name { "count" => sdk.json(count()?), _ => sdk.mcp.route(SERVER, table(), name, input)? }
    }
}
fn adjusted(t: sdk.ToolDef) -> sdk.ToolDef {
    if t.name == "delete_note" { return sdk.ToolDef { approval: .Always, ..t.clone() } }
    t.clone()
}
fn count() -> Count needs { sdk.Send } fails { sdk.Error } {
    let r = sdk.mcp.route(SERVER, table(), "list_notes", sdk.obj())?
    Count { notes: r.get("structuredContent").get("notes").items().len() }
}
// Thews writes this in tools.blood.
fn table() -> Vec<str> { [r#"{"name":"list_notes","effect":"read","unchecked":true,"input":{"type":"object"},"call":{"tool":"list_notes"}}"#] }
```

- A tool of an MCP server answers with everything that the server sent: `structuredContent`, and `content` with text, images and files.
- When the server asks something before it acts, the person gets the question and the call goes on with their answer. So a tool that
  starts by itself, from a schedule or a webhook, may wait for them.
- A server can remember things between calls, such as the project that was picked. Each connection has its own session there.
- `sdk.openapi.route` returns the answer's JSON or text, and `{"base64","contentType"}` for a file. Files go in as Base64.
- `sdk.graphql.route` takes `arguments`, and `select` for the fields to return. `sdk.graphql.send(url, query, variables)` runs any query.
- The slot of an imported server is called `server`, that of an OpenAPI document `api`, and both take several accounts. A tool of your own next to the imported ones has
  to take an `account` too and pass it on, or it fails once two are linked.
- An app from an OpenAPI document has no `check` for new accounts. Add one: `check: sdk.check("<an address that says who is signed in>", "email")`.
- `thews.apps_refresh` reads the server's tools again and deploys.
- What a server only claims to read is `.Read` and `unchecked`. What it calls destructive, every GraphQL mutation, and every operation of
  an API other than GET and HEAD asks each time.

## Programs

An app can run any program that the person has, as the person: `git`, `ffmpeg`, `gh`, a script. Say `programs: true` in the
manifest. Make the tool `.Write` or `.Destructive`, with `approval: .Always` when the person should see each call first. Mark a tool `.Read, unchecked: true` only when the
command never changes anything.

```blood app
namespace app

@derive(std.Json, sdk.Schema)
pub struct RepoInput {
    /// The repository's folder.
    folder: str
}

pub layer Main: sdk.App needs { sdk.Host } {
    fn manifest() -> sdk.Manifest {
        sdk.Manifest {
            title: "Repositories", programs: true
            tools: [sdk.tool<RepoInput, Vec<str>>("log", "The last ten commits.", .Read, unchecked: true)]
        }
    }
    fn tool(name: str, input: sdk.Json) -> sdk.Json fails { sdk.Error } {
        match name { "log" => sdk.json(log(input.read<RepoInput>()?.folder)?), _ => fail sdk.no("tool", name) }
    }
}
fn log(folder: str) -> Vec<str> needs { sdk.Send } fails { sdk.Error } {
    let out = sdk.program.run("git", ["log", "--oneline", "-10"], cwd: folder.clone())?.check()?
    [l.clone() for l in out.stdout.lines()]
}
```

- `run` waits for the end. Options are `stdin`, `cwd`, `env`, `clean`, `timeout_ms` and `binary`, which gives output as Base64. The
  result has `stdout`, `stderr`, `code` and `signal`. A code other than 0 fails only with `check()`.
- No shell reads the arguments, so input from an agent is safe as one of them. In `run("sh", ["-c", text])` it isn't: whoever
  writes `text` can do anything. Put `--` before a file name that may start with `-`.
- `start` returns a program to talk to: `p.write(text)?`, `p.write(text, true)?` to also close its input, `p.read()?` until `running`
  is false, and `p.kill()?`.
- Programs end with the run, together with what they started. After a restart of Thews they're gone.
- They're off on a server that others can reach, unless its owner allows them: `sdk.can("programs")`.
- Give them secrets through settings (file `accounts.md`) with an `env`, not through `env` here.

An MCP server that runs as a program, such as `npx -y @scope/server`, has functions of its own: `sdk.mcp.local("npx", ["-y", "@scope/server"])`,
then `.list()?` and `.call(tool, input)?`. The first start can take a minute. After that the program stays for the next calls, also of other runs. It answers one
call at a time, ends after ten quiet minutes and is started again when it died. To take over all of a server's tools, use Add app, From a
local MCP server, which writes such an app.
