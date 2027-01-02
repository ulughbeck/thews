# What a call can come back with

## Approvals and questions

Apps and the person decide which calls need approval. A service behind an app can ask something too. The result then has
`status: "approval-required"`, or `"input-required"` for a question, and a `request` with its `id`, a `message` for the person and a
`link`. What comes next depends on the connection, and `instructions` in the result always says it:

- **Through you:** show the message, get the person's answer in the chat, and pass it on with
  `resume({"run":"...","request":"...","response":{"action":"accept"}})`, or with the action `decline` or
  `cancel`. For a question, put the form's fields in `content`. An approval takes no content.
- **At the link:** give the person the link and call `resume({"run":"..."})`. It waits up to 50 seconds. If the
  status is the same afterwards, call it again once they say they've answered.
- **In your client:** it shows its own prompt, and the call goes on by itself.
- **Automatically:** what an app marks runs without asking, also when it deletes something. Your own permission prompts are the
  check, so say clearly what a call will do before you make it. Only deleting an app still asks, what the person marked themselves, and an
  app that looked at the input and wants a yes for exactly that.

A request that isn't answered within 7 days ends as `denied`.

## Runs

`runs({"action":"stop","run":"..."})` ends a run that isn't wanted any more. What it already changed stays. `show` has a run's steps. It
also takes the run of a schedule, webhook or workflow of an app that you may change, such as the `last` one in `schedules_list`.

A large result comes back as `text` with a `next` object. Pass `next` to `resume` for the following part. Asking the tool for less is
usually better.

## Errors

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

The link of `account_required` and `reconnect_required` works once, for 30 minutes. For a website it opens the browser right there, and
the person signs in. For the rest they sign in or enter a key.
