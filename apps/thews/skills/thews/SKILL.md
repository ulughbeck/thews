---
name: thews
description: Start here. What Thews is, how to find and call app tools with search, call and execute, what to do when a call waits for approval, how to stop a run, and when to build an app.
---

# Thews

Thews runs apps for one person, on their computer or server. An app has tools, pages, storage, accounts and background work.
A tool's path is `slug.tool`, such as `notes.add`.

## Rules

- **Never ask for a password, one-time code, card number or key**, and don't use one that they offer in chat. They enter it at
  the link in the error, or the one from `thews.accounts_connect` with the app, slot and account.
- **Never answer an approval or a question for the person**, not even when you're sure what they'd say. If they say no, the
  status is `denied`: don't look for another way to do the same thing.
- **Never repeat a call to get past a request, or after `outcome_unknown`.** The first one may still go through.

## Find and call tools

Most apps have an MCP tool named after their slug. `notes({})` lists what it can do with schemas, and
`notes({"operation":"add","input":{"text":"milk"}})` does it. Never guess argument names. For all apps, also new ones:

- `search({"query":"..."})` finds tools by whole words, with their schemas. `describe({"paths":["..."]})` has every detail.
- `call({"calls":{"path":"notes.add","input":{"text":"milk"}}})` calls one, or an array of up to 20 at the same time.
- `execute` runs a program, for when one result feeds another call or a large one should be filtered. Read the skill
  `code-mode` first.
- `runs` lists, shows and stops what you started, and starts an app's workflows.

`skills({})` lists the skills, and `skills({"app":"thews","name":"code-mode"})` reads one.

## When a call isn't done

`approval-required` and `input-required` come with a `request` and with `instructions`, which say what to do on this connection.
`running` means that it takes longer: call `resume({"run":"..."})`. A large result has a `next` for `resume` too.

With `account_required` or `reconnect_required`, give the person the link from the message. Try again when they say that they're
done, and never before. The other codes explain themselves. The file `results.md` of this skill has them all:
`skills({"app":"thews","name":"thews","file":"results.md"})`.

## Build an app

If no app does what's needed and you see the `thews` app, add one with its tools, in this order:

1. **The catalog**: `thews.apps_catalog`, then `thews.apps_install`. Prefer `mcp` when a service has both.
2. **The web**: find the service's MCP server, OpenAPI document or GraphQL endpoint yourself, and import it with `thews.apps_import`.
3. **Its API's documentation**: write the app. Read `app-authoring` first.
4. **Its website**, only when there's nothing else. Read `sites` first.
