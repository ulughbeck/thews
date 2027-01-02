# Dates and libraries

They're in every app and program, without installing anything.

## Dates and times

Times are RFC 3339 text in UTC, such as `sdk.now()?`. They sort and compare as text. A `Zone` turns them into what people somewhere see, and back.
It follows summer time. `sdk.time.home()` is the zone that the person's computer is set to, so use it for what "today" means.

```blood part
pub fn remind(wall: str) -> str needs { sdk.Read } fails { sdk.Error } {
    let home = sdk.time.home()?                        // or sdk.time.zone("Asia/Tashkent")?
    let at = home.instant(wall)?                       // "2026-07-01T09:00" is "2026-07-01T04:00:00Z"
    let today = home.day(sdk.now()?)?                  // when today began there. home.day(at, 1)? is the next midnight
    let later = home.shift(at, 7)?                     // the same time a week later. home.shift(at, 0, 1)? is a month later
    let days = sdk.time.between(today, at)? / 86400    // seconds as days
    "${home.show(at, "%A, %-d %B, %H:%M")?}, in $days days, and again on ${home.date(later)?}"
}
```

`show` knows `%Y %m %d %H %M %S`, `%A` and `%B` for names, `%a` and `%b` for short ones, and `%-d`, `%-m` and `%-H` without a zero. `home.local(at)?`
is RFC 3339 with the place's offset.

## Libraries

These are there in every app and program, by their names. What you don't use isn't in the app. They only compute: read files with `sdk.files`, and
send with `sdk.http`. Each has its own errors, so turn them into yours with
`catch { e => fail sdk.invalid("$e") }`. That works for one call at a time: read what you need from `sdk` on a line of its own first.

| Library | For |
|---|---|
| `dom` | Reading HTML with selectors |
| `sheets` | CSV and Excel files (`.xlsx`), both ways |
| `mail` | Mail messages, both ways, with attachments |
| `decimal` | Money and other exact numbers |
| `regex` | Regular expressions |
| `xml`, `yaml` | These formats. RSS is XML. Write it with `xml.Writer`, which escapes what it gets |
| `pdftext` | The text of a PDF, page by page: `pdftext.read(sdk.files.read("bill.pdf")?)`. Not for scans or encrypted files |
| `zip`, `pdf` | ZIP archives, and the pages, title and bookmarks of PDFs. For their text, take `pdftext` |
| `md`, `html` | Markdown to HTML, and HTML that is safe to put text into |

Base64, SHA-256, checksums, gzip, JSON and URLs are in Blood's standard library: `std.enc`, `std.crypto`, `std.hash`, `std.compress`,
`std.json`, `std.url`. The exact functions of every library here are in the reference: the files `api/zip.md`, `api/yaml.md` and so on.

**HTML.** `sdk.site.get` has a page's text, links and forms, which is often enough. For the rest, take the HTML and select. A node is a number.

```blood part
@derive(std.Json, sdk.Schema) pub struct Price { name: str, price: str, link: str }

pub fn prices(url: str) -> Vec<Price> needs { sdk.Read } fails { sdk.Error } {
    let page = dom.parse(sdk.http.get(url)?.check()?.body)
    let out: Vec<Price> = []
    for row in page.all("table.prices tr[data-id]") catch { e => fail sdk.invalid("$e") } {
        let cells = page.within(row, "td") catch { e => fail sdk.invalid("$e") }
        if cells.len() < 2 { continue }
        let link = page.within(cells[0], "a") catch { e => fail sdk.invalid("$e") }
        out.push(Price { name: page.text(cells[0]), price: page.text(cells[1]), link: if link.is_empty() { "" } else { page.attr(link[0], "href") } })
    }
    out
}
```

`page.first("h1")?` is an option, and `page.rows(table)` gives a whole table as text. Selectors have tags, `#id`, `.class`, `[name^="value"]`,
`:first-child`, `:last-child`, `:nth-child(2)`, `:not(..)`, `>`, `+`, `~` and commas.

**Tables in files.** Reading gives rows of text, with dates as `2026-07-01`. Writing Excel takes cells, so that numbers stay numbers.

```blood part
pub fn convert(file: str) -> u64 needs { sdk.Read, sdk.Write } fails { sdk.Error } {
    let text = sdk.files.text(file)?
    let rows = sheets.read_csv(text) catch { e => fail sdk.invalid("$e") }
    let cells: Vec<Vec<sheets.Cell>> = [[sheets.Cell.Text("Name"), .Text("Due"), .Text("Amount")]]
    for r in rows { if r.len() == 3 { cells.push([.Text(r[0].clone()), .Date(r[1].clone()), .Number(std.num.parse_f64(r[2]) ?? 0.0)]) } }
    let book = sheets.write_xlsx([sheets.Table { name: "Bills", rows: cells }]) catch { e => fail sdk.invalid("$e") }
    let _ = sdk.files.put("bills.xlsx", book, "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")?
    let data = sdk.files.read("bills.xlsx")?
    let back = sheets.read_xlsx(data) catch { e => fail sdk.invalid("$e") }
    back[0].rows.len()
}
```

**Mail.** This makes and reads messages. Sending is a request, such as Gmail's, which takes the whole message as Base64.

```blood part
pub fn answer(raw: str, text: str) -> sdk.Json needs { sdk.Read, sdk.Send } fails { sdk.Error } {
    let bytes = std.enc.base64_decode_vec(raw, .UrlNoPad) ?? fail sdk.invalid("the message isn't Base64")
    let got = mail.read(bytes) catch { e => fail sdk.invalid("$e") }
    let r = mail.reply(got, "Me <me@example.com>", text, sdk.now()?)
    r.files.push(mail.File { name: "notes.txt", kind: "text/plain", data: std.bytes.of_str("Hello") })
    let ready = std.enc.base64_str(mail.write(r) catch { e => fail sdk.invalid("$e") }, .UrlNoPad)
    sdk.http.send_json("POST", "https://gmail.googleapis.com/gmail/v1/users/me/messages/send", sdk.obj().set("raw", ready), slot: "gmail")?
}
```

**Money, patterns and feeds.**

```blood part
pub fn total(amounts: Vec<str>) -> str fails { sdk.Error } {
    let sum = decimal.Decimal.ZERO
    for a in amounts {
        let one = decimal.Decimal.parse(a) catch { _ => fail sdk.invalid("$a isn't an amount") }
        sum = sum.checked_add(one) catch { _ => fail sdk.invalid("the amounts are too large") }
    }
    sum.to_str()
}

pub fn order_numbers(text: str) -> Vec<str> fails { sdk.Error } {
    let m = regex.Matcher.compile("[A-Z]{2}-\\d{4,}", regex.CompileOptions {}) catch { _ => fail sdk.invalid("the pattern is wrong") }
    let out: Vec<str> = []
    let found = regex.find_all(m, text)
    for i in 0..found.len() { out.push(text[found.get(i).lo..found.get(i).hi].clone()) }
    out
}

/// The titles of an RSS or Atom feed.
pub fn titles(feed: str) -> Vec<str> fails { sdk.Error } {
    let s = xml.Scanner.new()
    s.push(std.bytes.of_str(feed))
    s.finish()
    let out: Vec<str> = []
    let inside = false
    while (s.next() catch { e => fail sdk.invalid("the feed can't be read: $e") }) is .Token { token: t } {
        if t.named(s.buffer(), "title") { inside = t.kind is .StartTag }
        if inside && t.kind is .Text { out.push(xml.decode(t.content(s.buffer()))) }
        if inside && t.kind is .Cdata { out.push(std.text.from_utf8_lossy(t.content(s.buffer()))) }
    }
    out
}
```
