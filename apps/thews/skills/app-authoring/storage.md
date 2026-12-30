# Keeping data

Each app has its own keys, SQLite database, files and cache. Its accounts and other apps share nothing by themselves: put the account's ID into the key or a column when
data belongs to one.

## Keys and values

`sdk.kv` is enough for a setting, a counter or a few hundred things. Take SQL to search, sort, join or count.

```blood part
@derive(std.Json) struct Note { title: str, body: str = "" }

pub fn save(id: str, n: Note) needs { sdk.Write } fails { sdk.Error } { sdk.kv.set("note/$id", n)? }
pub fn load(id: str) -> Note needs { sdk.Read } fails { sdk.Error } { sdk.kv.get<Note>("note/$id")? ?? fail sdk.not_found("There is no note $id") }
/// One call gives at most 1000. A page can be shorter than asked, so only an empty one is the end.
pub fn each_title() -> Vec<str> needs { sdk.Read } fails { sdk.Error } {
    let out: Vec<str> = []
    let after = ""
    loop {
        let page = sdk.kv.list("note/", 1000, after)?
        if page.is_empty() { return out }
        for e in page { out.push(e.value.read<Note>()?.title.clone()); after = e.key.clone() }
    }
}
```

Two runs that read, count up and write at the same time lose one. Count in SQL instead: `update counts set n = n + 1`. When you add a field to a stored struct, give it a
default, or the old values can't be read any more.

## SQL

Each app has its own SQLite database. Pass values as `?` parameters, never inside the text. Rows are structs named after the
columns. SQLite has no booleans, so read them as numbers. Bytes go in with `sdk.sql.blob(data)` and come out as Base64. Foreign keys
are on.

```blood part
@derive(std.Json) struct Book { id: u64, title: str }

pub fn add_book(title: str, tags: Vec<str>) needs { sdk.Write } fails { sdk.Error } {
    // One transaction: if a statement fails, none of them did anything.
    let list = [sdk.sql.run("insert into books (title) values (?)", [sdk.json(title)])].to_vec()
    for t in tags { list.push(sdk.sql.run("insert into tags (book, name) select max(id), ? from books", [sdk.json(t)])) }
    let _ = sdk.sql.batch(list)?
}
pub fn lend(id: u64, to: str) needs { sdk.Write } fails { sdk.Error } {
    // Two calls can come at once. So the change says what it expects, and fails with `conflict` when no row fits.
    let _ = sdk.sql.batch([
        sdk.sql.must(1, "update books set lent = 1 where id = ? and lent = 0", [sdk.json(id)])
        sdk.sql.run("insert into loans (book, person) values (?, ?)", [sdk.json(id), sdk.json(to)])
    ])?
}
pub fn find_books(word: str) -> Vec<Book> needs { sdk.Read } fails { sdk.Error } {
    sdk.sql.query<Book>("select id, title from books where title like ?", [sdk.json("%$word%")])?
}
```

- A statement has up to 100 KB and 1000 parameters. For a longer list, pass it as one: `where id in (select value from json_each(?))` with `sdk.json(ids)`.
- One call is one statement. A batch has up to 1000. A query gives up to 50,000 rows and has 10 seconds.
- `Done.last_insert_rowid` has the new row's ID, also in a batch.

Each call is a transaction of its own. A batch can also have a `select`, and its `Done` has the rows. The engine isn't SQLite's own, and lacks a few things:
`with` works only in front of a `select` and isn't recursive, a value in `values (..)` can't be a subquery (use `insert into .. select`), and
`pragma`, `attach` and `vacuum` aren't available. Full-text search with `fts5` is.

## Migrations

The app's tables come from numbered SQL files, such as `migrations/0001_books.sql`:

```sql
create table books (id integer primary key, title text not null, lent integer not null default 0);
create table tags (book integer not null references books (id) on delete cascade, name text not null);
create table loans (book integer not null references books (id), person text not null);
```

- A deploy runs the ones that the app's database hasn't seen, in the order of their numbers and in one transaction, right before the
  version goes live. If one fails, the deploy fails with SQLite's reason, nothing is changed, and the old version stays.
- One that was applied can't be changed, renamed or removed any more, and the next one needs a higher number. To change a table, add a
  file: `0002_isbn.sql` with `alter table books add column isbn text`.
- Going back to an older version doesn't undo migrations or data. The older code then works with the newer tables, so prefer changes
  that it can live with, such as new columns with a default.
- A file has up to 100 KB. Foreign keys aren't enforced while migrations run, so a table can be replaced by a new one, but they are
  checked at the end.
- **A migration that changes or removes data runs at once, like any other.** Nobody is asked. Thews copies the app's database first, and `apps_deploy` says so in
  `note`. Only the person can undo such a version, on the app's Versions page, which brings back the data from before. So tell them what was removed.
## Files that an app keeps

A file has up to 1 GB, and all files of an app 5 GB together. Names can have slashes. `put` replaces a file, `append` adds to one, and
`read` gives a part of up to 24 MB. Large ones should go past the app: `download` writes an answer straight into a file, and `file` in a
request sends one.

A tool that makes a file for the person returns its `Info`. The `url` in it is where they download the file, so an agent passes that on. No Base64 is needed:

```blood part
pub fn report(rows: Vec<Vec<str>>) -> sdk.files.Info needs { sdk.Write } fails { sdk.Error } {
    let cells: Vec<Vec<sheets.Cell>> = [[.Text(c.clone()) for c in r] for r in rows]
    let book = sheets.write_xlsx([sheets.Table { name: "Report", rows: cells }]) catch { e => fail sdk.invalid("$e") }
    sdk.files.put("report.xlsx", book, "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")?
}
```

```blood part
pub fn archive(url: str) -> sdk.files.Info needs { sdk.Host } fails { sdk.Error } {
    let film = sdk.http.download(url, "films/latest.mp4", slot: "camera")?
    let sent = sdk.http.fetch(sdk.http.Request {
        method: "POST", url: "https://api.example.com/upload", slot: "archive"
        form: [sdk.http.field("title", "Latest"), sdk.http.stored("film", film.name), sdk.http.attach("note", "note.txt", "Hello", "text/plain")]
    })?.check()?
    sdk.log("The archive answered ${sent.status}")?
    film
}
pub fn count_lines(name: str) -> u64 needs { sdk.Read } fails { sdk.Error } {
    let lines: u64 = 0
    let at: u64 = 0
    loop {
        let part = sdk.files.read(name, at, 4000000)?
        if part.is_empty() { return lines }
        for b in part { if b == '\n' { lines += 1 } }
        at += part.len()
    }
}
```

A request carries `body` for text, `bytes`, `form` for a multipart form, or `file` for the name of a stored file. An answer's text is in
`body`. When it isn't UTF-8, such as a picture, it is in `bytes`, and `data()` gives either as bytes. With `save: "name"` a request puts the
body of a successful answer in a file. All of this also works with `sdk.site.fetch`.

## Cache

`sdk.cache` keeps answers for a while, also in a `.Read` tool. It isn't storage: a value can be gone at any time, and each new version of
the app starts with an empty cache.

```blood part
@derive(std.Json) pub struct Repo { name: str, stars: u64 }

pub fn repos() -> Vec<Repo> needs { sdk.Read } fails { sdk.Error } {
    // New for a minute. For an hour after that, one caller loads it again while the others get the old one.
    sdk.cache.through("repos", 60000, sdk.cache.Options { stale_ms: 3600000, slot: "github" }) { try fetch_repos() }?
}
fn fetch_repos() -> Vec<Repo> needs { sdk.Read } fails { sdk.Error } { sdk.http.get_json("https://api.github.com/user/repos", slot: "github")? }
```

- Put everything the value depends on into the key. `slot` keeps the values of each account apart, and drops them when someone signs in
  to the account again.
- When loading fails and there's an old value, that one is given.
- A run ends when it answers, so nothing is loaded in the background: the caller that finds an old value waits for the new one. If
  nobody should wait, let a schedule fill the cache: `sdk.cache.set("repos", fetch_repos()?, 600000)`.
- A value has up to 2 MB, all of an app's together 128 MB, and none lasts longer than a week.

## Changes outside and inside

A request to a service and a change in your own tables can't be one transaction. Do it in this order, so that a run that stops in between leaves a trace:

1. Write a row that says what you're about to do, with a status such as `sending`.
2. Send the request. Give the service the row's ID as an idempotency key, if it takes one.
3. Write down the result.

After `outcome_unknown`, look at the service before sending again. For work that has to go on after a failure or a restart, use a workflow: file `background.md`.
