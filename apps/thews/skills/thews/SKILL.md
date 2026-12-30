---
name: thews
description: Start here. What Thews is, how to find and call app tools with search, call and execute, what to do when a call waits for approval, how to stop a run, and when to build an app.
---

# Thews

## What Thews is

Thews runs apps for one person, on their computer or server. An app is a Blood program that
offers tools, storage, pages, accounts and background work. You reach every app
through the MCP tools `skills`, `search`, `describe`, `call`, `execute` and `resume`.
`runs` looks after what you started. One app comes with Thews and is called `thews`: its tools build the
others and set them up. You only see it when you may manage apps. A tool's path is `slug.tool`, such as `notes.add`. Credentials stay
with Thews: the person enters them in the dashboard, never in chat, tool
input or source code.

This is the `thews` skill. `skills({})` lists the others. Read one with
`skills({"app":"thews","name":"code-mode"})`.

## Find and call tools

Usually each app also has an MCP tool of its own, named after its slug. Its description lists
what it can do. `notes({"operation":"add","input":{"text":"milk"}})` is the same as calling
`notes.add` below, and `notes({})` lists its tools with their schemas. An app that isn't
in your tool list may be new: `search` finds it right away.

`search({"query":"..."})` returns exact paths and input schemas, best matches first. It looks for
whole words. `apps` lists the apps on the page with their linked accounts, and `unavailable` those that can't
be used now, and why. `describe({"paths":["..."]})`
returns whole descriptions and output schemas. Never guess argument names.

Call one tool with `call({"calls":{"path":"notes.add","input":{"text":"milk"}}})`. An array of
up to 20 calls runs at the same time, for calls that don't depend on each other. Each result
has a `status`, and `ok` with its `value` or `error`.

Write a program for `execute` when one result feeds another call, or when a large
result should be filtered before it reaches you. Read the `code-mode` skill first.

A large result comes back as `text` with a `next` object. Pass `next` to `resume`
for the following part. Asking the tool for less is usually better.

## Approvals and questions

Apps and the person decide which calls need approval. When one does, the result has
`status: "approval-required"`, or `"input-required"` for a question, and a `request`
with its `id`, a `message` for the person and a `link`. What comes next depends on the
connection, and `instructions` in the result always says it:

- **Through you:** show the message, get the person's answer in the chat, and pass it on with
  `resume({"run":"...","request":"...","response":{"action":"accept"}})`, or with the action `decline` or
  `cancel`. For a question, put the form's fields in `content`. An approval takes no content.
- **At the link:** give the person the link and call `resume({"run":"..."})`. It waits up to 50 seconds. If the
  status is the same afterwards, call it again once they say they've answered.
- **In your client:** it shows its own prompt, and the call goes on by itself.
- **Automatically:** what an app marks runs without asking, also when it deletes something. Your own permission prompts are the
  check, so say clearly what a call will do before you make it. Only deleting an app still asks, what the person marked themselves, and an
  app that looked at the input and wants a yes for exactly that.

Never answer for the person, not even when you're sure what they'd say. Never repeat the call or run
the program again to get past a request: that starts a second run, and the first may still go
through. If the person says no, the status is `denied`. Don't look for another way to do the same thing.

Nobody waits forever: a request that isn't answered within 7 days ends as `denied`.

A status of `running` means the work isn't finished. Use `resume` for that too. `runs({"action":"stop","run":"..."})`
ends a run that isn't wanted any more. What it already changed stays. `runs` also lists what you started, shows a run's
steps, and starts an app's workflows. `show` also takes the run of a schedule, webhook or workflow of an app
that you may change, such as the `last` one in `schedules_list`.

## When a call fails

- `invalid`: fix the input. `describe` shows the schema.
- `not_found`: the path or ID is wrong, or this connection can't see that app.
- `denied`: the person or their settings refused it, or the service did (its message says so).
- `conflict`: something changed in the meantime or exists already. Read it again.
- `setting_required`: the person has to fill in a setting of the app. The message says where.
- `unsupported`: this computer or service can't do it.
- `account_required`: the app has no account for this service yet. The message has a link.
- `reconnect_required`: the account's sign-in has ended, or the service refused its credentials. The message has a link too.
- `upstream`: the service the app talks to failed. Its message says more.
- `busy`, `limit`: wait, or ask for less.
- `outcome_unknown`: the change may have gone through. Check before trying again.

Give the person the link from `account_required` or `reconnect_required`. For a website it opens the browser right there, and they
sign in. For the rest they sign in or enter a key. It works once, for 30 minutes. Try the call again when they say that they're
done, and never before.

Passwords, one-time codes and card numbers are theirs to type. When a site wants one, tell them which page asks for it and give them
the link: from the error, or from `thews.accounts_connect` with the app, slot and account. Don't ask for a password or a key
yourself, and don't use one that they offer in chat.

## Build an app

If no app does what's needed and you see the `thews` app, you can add one with its tools. Go in this order:

1. **The catalog.** `thews.apps_catalog` with `{"query":"calendar"}` searches thousands of services, and `thews.apps_install` with
   `{"entry":"google-calendar"}` adds one. Prefer `mcp` when a service has both. The page at `docs` says how to get access. When the reply has a `url`, give it to them:
   the app appears once they've signed in.
2. **The web.** When the catalog has nothing, search for the service's own MCP server, its API's documentation, an OpenAPI document or a GraphQL
   endpoint, and how to get a key. Do that yourself. Don't ask the person for an address that a search finds.
3. **What you found.** Import an MCP server, an OpenAPI document or a GraphQL endpoint with `thews.apps_import`. For an API that only has pages to
   read, write the app from them.
4. **Its website**, only when there's nothing else. Explore it with `thews.explore_look`, then build on the simplest request that works.
   A finished tool uses the browser only when every direct request failed.

Read `app-authoring` before 3, and `sites` before 4. Importing is quicker and more complete than writing the app.
