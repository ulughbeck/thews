# Work by itself: schedules, webhooks, workflows and events

Watching a page is in `websites.md`.

## All of them in one app

```blood app
namespace app

@derive(std.Json, sdk.Schema)
pub struct Choice {
    /// Send the report?
    send: bool
}
@derive(std.Json) struct Paid { id: str, amount: u64 }

pub layer Main: sdk.App needs { sdk.Host } {
    fn manifest() -> sdk.Manifest {
        sdk.Manifest {
            title: "Reports"
            schedules: [sdk.cron("morning", "30 7 * * MON-FRI", "Europe/Berlin"), sdk.every("poll", 300, title: "Look for news")]
            workflows: [sdk.WorkflowDef { name: "report", description: "Asks, then sends.", effect: .Write }]
            webhooks: [sdk.hooks.stripe("paid", title: "Payments")]
            events: ["sent"], subscriptions: [sdk.SubscriptionDef { source: "notes", name: "added" }]
        }
    }
    fn schedule(name: str, _input: sdk.Json) -> sdk.Json fails { sdk.Error } {
        match name {
            "morning" => sdk.json(sdk.start_workflow("report", sdk.Empty {})?),
            "poll" => sdk.null(),
            _ => fail sdk.no("schedule", name),
        }
    }
    fn workflow(name: str, _input: sdk.Json) -> sdk.Json fails { sdk.Error } {
        if name != "report" { fail sdk.no("workflow", name) }
        sdk.sleep(3600000)?
        if sdk.ask<Choice>("Send today's report?")?.send { sdk.publish("sent", sdk.now()?)? }
        sdk.null()
    }
    fn webhook(name: str, req: sdk.WebhookRequest) -> sdk.Answer fails { sdk.Error } {
        if name != "paid" { fail sdk.no("webhook", name) }
        let p: Paid = req.json()?
        // The key makes sure that one payment starts one workflow, however often its delivery comes.
        let _ = sdk.workflows.start("report", p, p.id)?
        sdk.hooks.ok()
    }
    fn event(_name: str, event: sdk.Event) -> sdk.Json fails { sdk.Error } {
        sdk.log("${event.source} added ${event.payload.get("title")}")?
        sdk.null()
    }
}
```

## Schedules

- `sdk.every` takes 60 seconds to a year. `sdk.daily` takes an hour and a minute in UTC. `sdk.cron` takes five fields (minute, hour, day of
  the month, month, day of the week) and a time zone such as `Asia/Tashkent`. It follows the clocks there: a time that they skip in
  spring runs when they jump, and one that comes twice in autumn runs once.
- The person can change the times and the input, and make schedules of their own that call any tool of the app with an input. So a job
  that people want at their own times needs only a tool.
- One run at a time. After a pause, a schedule that is late runs once. It skips its times while an account or a setting is missing, and
  the dashboard says which.
- `thews.schedules_run` runs one now, to try it. `thews.schedules_set` turns one on, and asks the person.
- The person chooses for each schedule whether approvals on the way are given, because they turned it on, or wait for them.

## Webhooks

`sdk.hooks` knows how `github`, `slack`, `stripe`, `shopify`, `x` and services with [Standard Webhooks](https://www.standardwebhooks.com/)
(`standard`) sign. `hmac` and `token` cover most others, `unsigned` checks nothing, and an `sdk.WebhookDef` describes any other
signature. The host checks it over the exact bytes, together with its time, before the app runs. It also answers the checks of an
address that Slack and X make. The app never gets the secret.

- `req` has `method`, `query`, `headers`, `body`, `json<T>()?` and `bytes()`. Answer with `sdk.hooks.ok()`, `text`, `json` or `status`.
- Be quick: store the delivery or start a workflow, and answer. After 8 seconds, or when the run pauses, the sender hears `202` and
  the run goes on. A failure is a `500`, so that the sender tries again, or `400` for `invalid`, `403` for `denied` and `404` for `not_found`.
- The host drops a delivery that it had in the last week, by its ID or signature, unless the first one failed. `id_field` names a field
  of the JSON body that has the ID, when no header does.
- `thews.webhooks_try` gives the app a delivery that you made up, without a signature and also while the webhook is off, and says what the sender would hear. The app
  does with it what it does with a real one, so take data that you can delete again.
- A delivery has up to 1 MB. The header with the signature is gone when the app sees it.
- The person sets a webhook up on its page, step by step. Put what to do at the service into `guide:`, as Markdown. With `made: true` Thews
  makes the secret and the person copies it to the service. Otherwise they copy the service's secret to Thews.

A service with an API for it can be told by the app itself. Name a slot as `account:`. Then `register` runs for each account that is
linked there, and `unregister` when it's unlinked. If one fails, the person sees why and can try it again.

```blood app
namespace app

const API: str = "https://api.example.com"
@derive(std.Json) struct NewHook { url: str, secret: str }
@derive(std.Json) struct Hook { id: str }

pub layer Main: sdk.App needs { sdk.Host } {
    fn manifest() -> sdk.Manifest {
        sdk.Manifest {
            title: "Shop orders", webhooks: [sdk.hooks.hmac("orders", "X-Shop-Signature", account: "shop")]
            accounts: [sdk.SlotDef { name: "shop", provider: "example-shop", hosts: [API], methods: [sdk.auth.bearer()], many: true }]
        }
    }
    fn register(_webhook: str, r: sdk.Registration) -> sdk.Json fails { sdk.Error } {
        // `secret` is a stand-in, which the host replaces on the way to the slot's hosts.
        let made: Hook = sdk.http.send_json("POST", "$API/hooks", NewHook { url: r.callback.clone(), secret: r.secret()? }, slot: "shop")?
        sdk.json(made)
    }
    fn unregister(_webhook: str, r: sdk.Registration) fails { sdk.Error } {
        let hook: Hook = r.state.read()?
        let gone = sdk.http.fetch(sdk.http.Request { slot: "shop", method: "DELETE", url: "$API/hooks/${hook.id}" })?
        if gone.status != 404 { let _ = gone.check()? }
    }
    fn webhook(_name: str, req: sdk.WebhookRequest) -> sdk.Answer fails { sdk.Error } {
        sdk.kv.set("order/${req.account}/${req.header("X-Order-Id")}", req.json<sdk.Json>()?)?
        sdk.hooks.ok()
    }
}
```

Both use the account without naming it. `register` can run twice for one account, so replace an earlier registration if the service keeps
several. Linking an account is enough: nobody has to turn the webhook on.

## Workflows

A workflow is a run that can sleep for days, ask the person and survive a restart. What it did isn't done again: the host answers from its
record. Only when Thews stops in the middle of a change, such as a POST, nobody knows whether it went through. The run then ends as `outcome_unknown`. A run keeps
the version it began with, so one that sleeps through a deploy goes on with the old code on the new tables.
 `effect` is the most it does, `.Destructive` by default. A `.Read` workflow can't change anything. `approval: .Always` asks before each start
from outside.

```blood part
pub fn publish_report(id: str) -> str needs { sdk.Host } fails { sdk.Error } {
    // Picked before the step, so that every try uses the same one and the service can tell them apart.
    let key = sdk.random()?
    let url = sdk.step("upload", sdk.Retry { times: 3, delay_ms: 2000, timeout_ms: 30000 }) { try upload(id, key) }?
    sdk.sleep_until("2027-01-01T09:00:00Z")?
    url
}
@derive(std.Json) struct Upload { id: str }
fn upload(id: str, key: str) -> str needs { sdk.Send } fails { sdk.Error } {
    let headers = Map.new()
    headers.insert("Idempotency-Key", key.clone())
    let r: sdk.Json = sdk.http.send_json("POST", "https://api.example.com/reports", Upload { id: id.clone() }, headers: move headers)?
    r.get("url").as_str()?
}
```

- `sdk.step` names a part of the work, and tries it again after an error that may pass. `times: 3` means up to three more tries, and without it there are none. The time between tries doubles, or stays with
  `backoff: .Constant`. `timeout_ms` limits each try. `invalid`, `denied` and the like end it at once, and so does `outcome_unknown`:
  the change may have gone through.
- `sdk.workflows.start(name, input, key)` starts one run for each key, for 30 days. `get(run)`, `list(name)` and `stop(run)` look after the app's own runs.
- `sdk.ask` fails with `denied` when the person says no, so catch that if the work should go on. Without an answer in 7 days the run ends.
- Requests at the same time: `sdk.http.get_all(urls)` and `sdk.http.all([..])`. Tool calls: `sdk.call_all`.

## Events

`sdk.publish("sent", payload)` tells the apps that list it under `subscriptions`, and the agents of the person whose program supports MCP events. A payload has up to
64 KB, and should be an object: an agent gets anything else as `value`. Put an ID in it, so that who listens can look the rest up. A chain of apps that answer each other's events stops after 8 steps.

### Events of Thews

Thews publishes three events of its own, for when something needs the person. An app hears them with the source `thews`, for example to
send a message. Agents hear them as `thews.run_failed` and so on.

| Event | When | Payload, beside `reason` and `link` |
| --- | --- | --- |
| `run_failed` | A schedule, webhook, watcher, event or workflow failed, or nobody knows whether its change went through | `run`, `app`, `title`, `kind`, `name`, `code` |
| `approval_waiting` | A run waits for a yes (`kind` is `approval`) or an answer (`input`), and no agent asks for it in its chat | `run`, `approval`, `app`, `title`, `kind`, `name` |
| `sign_in_needed` | An account stopped working and has to be connected again | `account`, `label`, `provider` |

```blood app
namespace app

@derive(std.Json) struct Note { title: str = "", label: str = "", reason: str, link: str }

pub layer Main: sdk.App needs { sdk.Host } {
    fn manifest() -> sdk.Manifest {
        sdk.Manifest { title: "Tell me", subscriptions: [sdk.SubscriptionDef { source: "thews", name: n.clone() } for n in ["run_failed", "approval_waiting", "sign_in_needed"]] }
    }
    fn event(name: str, event: sdk.Event) -> sdk.Json fails { sdk.Error } {
        let n: Note = event.payload.read()?
        // Send this to where the person reads it.
        sdk.log("$name: ${n.title}${n.label}. ${n.reason} ${n.link}")?
        sdk.null()
    }
}
```

`title` is the app's, and `name` the tool, schedule or workflow. The link opens the dashboard, and only the person can answer there. Each failure
is an event, so a schedule that fails every minute sends one every minute: remember in `sdk.kv` what you've told. A tool that someone calls,
or that another run calls, sends none, because the caller sees the error. Neither does what your app does with these events, so look at its
own runs while you try it. A connection with only some apps can't deploy an app that hears these events, because they're about every app.
