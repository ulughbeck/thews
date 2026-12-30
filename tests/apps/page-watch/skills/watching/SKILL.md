---
name: watching
description: How to watch web pages for changes and read what changed.
---
# Page watch

- `page-watch.watch` starts with the page as it is now. Pass `about` to look only at lines with a word in them, such as a product or a name. Without it, ads and dates count as changes too.
- The person turns on the schedule "Look for changes" once, under Schedules on the app's page. `page-watch.check` looks right away.
- `page-watch.read` reads any public page. When `needs_js` is true, the text is probably incomplete, and the page can't be watched.
- Other apps can react to a change: they subscribe to the event `changed`.
