---
name: tasks
description: How to manage tasks and follow up on them.
---
# Tasks

- `tasks.list` shows open tasks. Pass `{"show":"All"}` or `{"show":"Done"}` for the others.
- `due` is a day such as `2026-05-01`. Work out relative days yourself before calling `tasks.add`.
- `tasks.follow_up` returns at once. After the wait, the owner gets a question in the dashboard.
- A new note titled `todo: ...` in the Notes app becomes a task by itself.
