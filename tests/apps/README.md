# Example apps

Apps to read and to test Thews with. [The guide](../../apps/thews/skills/app-authoring/sdk.md) says how apps are written. `scripts/test-app notes` checks one and runs its tests.

## Tests of an app

`sdk.testing.Fake` stands in for the host. It has a real key-value store, files, a cache and a real SQLite database with the app's
migrations applied, so a mistake in a statement shows up in a test. The clock is fixed. Script other replies in the order they're asked
for, as an operation and its JSON, or as `{"error":{"code":"..","message":".."}}`. `sdk.testing.Sent` says what was asked. Put tests in
`app_tests.blood`:

```blood test
test "notes are saved, announced, found and deleted" {
    provide { sdk.testing.Fake([]) } {
        let note = add(AddInput { title: " Milk ", tags: ["shop"] })?
        assert note.title == "Milk"
        assert find(FindInput { query: "SHOP" })?.len() == 1
```

`tests/apps/tasks/app_tests.blood` uses the database, and `tests/apps/weather/app_tests.blood` scripts replies.

A page is tested without a browser, in `page_tests.blood`. `ui.testing.open` shows it, `click`, `fill`, `check` and `press` use it as a person does,
and `live`, `answer` and `refuse` stand in for the app. What can't be found fails, and the message lists what's there.

```blood pagetest
test "the form is empty after a task was added" {
    let s = ui.testing.open<Page, Msg>()?
    s.fill("Task", "Bins")?
    s.fill("Due", "2026-01-01")?
    s.click("Add")?
    let i = s.called(ADD)?
    assert i.title == "Bins" && i.due == "2026-01-01"
```

Also `s.shows(text)`, `s.text()`, `s.state()`, `s.path()`, `s.go(path)`, `s.watches(TOOL)` for the live queries' inputs, `s.wait(ms)` for `cx.after`, and `s.nodes()`
for every element.
