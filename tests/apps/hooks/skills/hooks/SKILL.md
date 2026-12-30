---
name: hooks
description: How to see what happened in the person's GitHub repositories.
---
# GitHub events

- `hooks.recent` lists what arrived, newest first. Pass `event` for one kind, such as `push`, `issues` or `release`.
- Nothing there? The person sets it up once, under Webhooks on the app's page, which says what to enter on GitHub. GitHub has to be able to reach Thews' address.
- Never ask for the signing secret in a chat. Thews makes it, and the person copies it to GitHub.
- Other apps can react by themselves: they subscribe to the event `received`.
