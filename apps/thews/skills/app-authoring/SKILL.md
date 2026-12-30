---
name: app-authoring
description: Build, change and deploy Thews apps in Blood, with tools, storage, accounts, pages, schedules, workflows and webhooks. Read before creating or changing an app.
---

# Build an app

An app is Blood source with `app.blood` at its root. It says what it offers in a manifest and
answers calls. Thews compiles it to WebAssembly, and it does everything through `sdk`. That includes
any web address and any program on the person's computer, which run as the person.

## What to read

These files come with this version of Thews, so prefer them to anything you remember. Read one with
`skills({"app":"thews","name":"app-authoring","file":"sdk.md"})`.

| Task | File |
|---|---|
| **Writing any app source: read this first** | `sdk.md` |
| Keys, SQL and migrations, files, a cache | `storage.md` |
| Requests, paging, keys and OAuth, WebSockets, the app's settings | `accounts.md` |
| Dates and time zones, HTML, CSV and Excel, mail, money, XML, PDF, ZIP | `libraries.md` |
| A page for people | `pages.md` |
| Schedules, webhooks, workflows, events | `background.md` |
| An app over a website | the skill `sites`, then `websites.md` |
| Changing an imported app, starting programs | `imports.md` |
| The name of a function | `api.md`, which lists all of them |
| Its exact signature | the namespace's file, such as `api/sdk.http.md`, `api/zip.md` or `api/std.enc.md` |
| How Blood itself works | `language.md`, when `sdk.md` isn't enough |

A one-off program for `execute` has its own skill, `code-mode`.

## First find out what the service offers

When the person wants an app for a service, look for these in order, and use the first one that does the job. After the catalog, search the
web if you can. Otherwise ask the person for links.

1. **The catalog.** `thews.apps_catalog` with `{"query":"mail"}` searches it and `thews.apps_install` with `{"entry":"linear-app"}` adds an
   app. It has thousands of services, each with its own MCP server or API. Adding one is an import, so what's said about imports below is
   true for it too. `slug` and `title` are optional.
2. **An MCP server from the service itself.** Look in its documentation for "MCP". Import it. If the only one you find is from
   someone else, ask the person before you use it: it would see their account.
3. **An API.** Import its OpenAPI or Swagger document, or its GraphQL endpoint, if it has one. Otherwise write tools from the API's documentation.
4. **The website.** Read the `sites` skill and follow its order: explore the site in a browser, then build on the simplest request that
   works, which is often a plain GET without a sign-in. It can break when the site changes, so say that you're doing this and why.

Only make the tools that the person needs. Then tell them which way you chose, and what they have to connect.

A program the person already has can also be the way, such as `gh`, `ffmpeg` or a script of theirs. See `imports.md`.

## Programs and the person's computer

`sdk.program` starts any program as the person, with all their rights. Nothing confines it. So:

- Use an API when there is one. Start a program for what only the computer can do.
- Say in the tool's description what it runs. Keep the tool `.Write` or `.Destructive` unless the command only looks, and add `approval: .Always` when the person
  should see each call first.
- Never pass an agent's input to a shell. Give it as one argument of a fixed command.
- Don't read or print credentials, or Thews' own data folder.
- Tell the person what a version with `programs: true` runs and why.

On a server that others can reach, programs and private addresses are off, and only its owner can turn them on.

## Import instead of writing

Thews can write the app from the address of an MCP server, an OpenAPI 3 or Swagger 2 document, or a GraphQL endpoint. Call
`thews.apps_import`, with `"kind":"openapi"` for a document and `"kind":"graphql"` for an endpoint:

```json
{"slug":"github","title":"GitHub","kind":"mcp","url":"https://example.com/mcp"}
```

Take the address from the service's own documentation, never from a guess, and leave out any key it may contain. Then
`thews.apps_deploy` it like one you wrote. It's ordinary source, so you can also change it: remove tools nobody needs, write
clearer descriptions, or correct an effect.

- When the server wants a sign-in first, the reply has a `url` and no app yet. Give it to the person. Once they've signed in, the app appears with the server's
  own tools, already deployed. `accounts_status` says when.
- Otherwise the whole order is: `apps_import`, `apps_deploy`, `accounts_connect` if a slot needs an account, `accounts_status`, and then one call that only reads.
- Change tools in `app.blood`, in `adjusted`. `tools.blood` is written again by itself when the server's tools change. Edits that aren't
  deployed stop that, so deploy them.
- With several accounts linked, each tool takes `account`, by name or ID.
- Where private addresses are off, only the person can import an OpenAPI document from one.
- A server that runs as a program, such as `npx -y @scope/server`, is imported by the person: Add app, From a local MCP server. Give them the
  command. Its secrets go into the form there. You can also write such an app with `sdk.mcp.local`.
- Limits are 2000 tools and 40 MB. Import a part of a larger API with `"only":"/repos"`, the start of its paths. Operations that Thews can't call are left out, so
  check that the ones you need are there.

## Write an app

Use the tools of the `thews` app:

1. `apps_create` with `{"slug":"todo","title":"To do","files":[{"path":"app.blood","text":"..."}],"deploy":true}` makes the app and compiles it. A slug has lowercase
   letters, digits, `-` and `_`.
2. On a compiler error the reply has `ok: false` and the `log`. The source is saved all the same, and an older version keeps running. Fix only what's wrong:
   `apps_save` with `{"slug":"todo","edits":[{"path":"app.blood","old":"push(x)","new":"push(x.clone())"}],"deploy":true}`. `old` has to be in the file exactly once.
3. For a new or rewritten file, give `files` to `apps_save`. It changes only those you name, and `remove` deletes some. Without `deploy`, what's live stays as it is,
   and `apps_deploy` builds it later.
4. `apps_source` with `{"slug":"todo"}` returns the files and their `revision`. Read them before you change an app that isn't yours, and pass the revision as `base`.
5. If it needs an account, look in `accounts_list` first: one that fits can be given to the app with `accounts_link`. Otherwise `accounts_connect` returns a link for
   the person, and `accounts_status` says when they're done.
6. Call the new tools with `call` to check them.
7. If it has a page, look at it with `apps_look`, also with `"phone":true`, and mend what's wrong or ugly. `pages.md` says how to click and type there.
8. Give the person the `url` from the reply, which opens the app's page or, without one, the app in the dashboard.

With a shell, you can work on a copy instead: `git clone <Thews' address>/git/todo`, where the password is the token of a
connection. `git push` saves and `git push -o deploy` also deploys, and prints the compiler's log. Ask
the person to sign Git in if it isn't. Never look for the token yourself.

`apps_versions` lists earlier builds and `apps_activate` returns to one. Going back doesn't undo changes to the app's data.
A connection limited to certain apps can only create and change those.

## Design tools for agents

- Name tools by what they do: `add`, `search`, `send_reply`. Describe the result and any limits in the first line,
  which is all that `search` shows.
- Give every tool typed input and output. Field comments become the schema's descriptions.
- Set the effect honestly: `Read` changes nothing, `Write` changes something, `Destructive` deletes, sends or pays.
  The person's own approval rules depend on it. `Read` is enforced: such a tool can't write to storage, publish events, or
  send anything but GET and HEAD. If an API needs POST to search, mark the tool `unchecked`. People then see that it may
  change things. A tool runs without asking unless it says `approval: .Always`, or `.Input` to decide
  by what it's given. Ask before what can't be taken back, costs money or reaches other people, and nothing else.
- Return the few fields a caller needs, with a limit and a way to get the next page.
- Fail with a code and a message that says what to do: `fail sdk.invalid("title is empty")`.

## Use what's there

Every app has libraries, without installing any: `dom` reads HTML with selectors, `sheets` reads and writes CSV and Excel, `mail` makes and reads
messages, and there are `decimal`, `regex`, `xml`, `yaml`, `zip`, `pdftext`, `pdf`, `md` and `html`. `sdk.time` knows time zones. Don't write
these by hand: `libraries.md` has examples.

## Keep data

- Tables come from SQL files in `migrations/`, such as `migrations/0001_books.sql`. A deploy runs the new ones. Never change one that was
  deployed: add another file. If one fails, the deploy says why and the old version stays live.
- One that changes or removes data runs at once, without asking. Thews keeps a copy from before, which only the person can bring back. So ask them first, and say what goes.
- Statements that belong together go in one `sdk.sql.batch`.
- A file for the person, such as an export: store it with `sdk.files.put` and return the `Info` that you get. Its `url` is where they download it.
- Pictures, PDFs and other large things are files: `sdk.files`, and `sdk.http.download` and `file` in a request to move them without
  taking them through the app.
- A service that sends news over a connection that stays open is one for `sdk.socket`. It works only while a run does, so for something that has to be
  noticed at any time, use a webhook or a schedule.
- For slow reads, use `sdk.cache.through`, and `sdk.http.get_all` for several addresses at once.

## Give people a page

A page (`page.blood`) is for what people want to look at or do themselves: lists they keep, boards, numbers over time. Skip it for apps that
only agents use.

- `pages.md` has a whole example. Start from it, and use the kit's parts before
  writing elements of your own: they fit phones, dark screens and screen readers.
- Everything goes through the app's own tools, so what the page does, agents can do as well. Write the tools first.
- Show loading, empty and failed states. `v.show` has the first and the last. Show what a click does at once with `expect`, and ask with
  `v.dialog` before something is gone for good.

## Work by itself

- **Schedules** follow a cron rule in a time zone. For a job that the person wants at their own times, write a tool: they can put any tool on a
  schedule themselves.
- **Webhooks**: use `sdk.hooks` for the service, so that Thews checks its signatures. If the service has an API to register one, name the account
  slot and write `register` and `unregister`. Otherwise put the steps for the person into `guide`. Store the delivery and answer at once.
- **Workflows** are for work that waits, asks or must survive a restart. Wrap calls that can fail for a moment in `sdk.step`, and start
  one with a key when the same thing could start it twice.

Schedules are off until they're turned on, and so are webhooks that don't register themselves. `schedules_set` and `webhooks_set` do it and ask the person. Try them
first: `schedules_run` starts a schedule now, and `webhooks_try` gives a webhook a delivery that you made up.

## Settings

Put what differs from person to person into the manifest's `settings`, never into the source. A call that needs a missing one fails with `setting_required`
and an address: give it to the person. Secrets that aren't sign-ins, such as a chat webhook's address, are secret settings. Never ask for one in chat.

## What agents get to know

You decide what an agent is told about the app, and where:

- **The app's `description`** in the manifest. The first 240 characters are in the app's own tool, so agents see them before they call
  anything. Say what the app is for, and what goes wrong if they don't know it: "Answers from saved data: call `refresh` first for recent days."
- **A tool's `description`** is seen when they look that tool up. Put there what matters for that tool only.
- **A skill** is seen only when an agent opens it, and many don't. Use it for what is too long for a description: an order of steps, a
  choice between tools, what to ask the person first. If it must be read before the first call, say so in the app's description:
  "Read its `triage` skill first." A simple app needs no skill.

Better than telling agents about a step is not needing it: if data can be old, let the tool refresh it or return its age.

A skill is an [Agent Skill](https://agentskills.io): `skills/name/SKILL.md`, which starts with `name` (the folder's) and `description`
between two `---` lines. Put long details in files beside it, and say in `SKILL.md` when to read which.

The app shows its site's logo by itself. Without an account slot, set `icon` in the manifest to the site's name, such as `"notion.so"`. Never draw a logo.

## Other apps

`sdk.call` and `sdk.tools` reach only the apps that the manifest lists in `calls`, whoever started the run. `denied` with "doesn't list it in `calls`" means that it's missing.

## Accounts

Declare a slot with the provider, the exact hosts and the ways to sign in. Then name the slot in each request, and
Thews adds the credential. The app never sees it. Try `sdk.auth.discover` first for OAuth, and give the slot a `check` when the
service has an address that says who is signed in. The first call without an account fails with a link where the person
connects one: give it to them. Don't ask for a key in chat, and never write one into source.

## Check your work

Compiling doesn't prove that it works, and Thews has no tool that runs tests. Call each tool with real input, including bad input, and read the results.
Then look at the app's page with `apps_look` and use it as the person would. Say what you couldn't check, and delete what you saved to try it out.
