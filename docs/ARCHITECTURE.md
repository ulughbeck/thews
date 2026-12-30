# How Thews works

The code says what Thews does, and its comments say why each part is the way it is. Here is only what no single file shows.
Don't list ops, limits, files or addresses here: they'd be wrong after the next change.

## The idea

One native process serves one owner: dashboard, API, MCP and Git. An app is Blood source, compiled to WebAssembly. It runs in a process
of its own that can do nothing but write one line of JSON, an op, and wait for the answer. The host decides whether the op is allowed,
adds the credential, does the work and writes both down in the journal.

The rest follows from that:

- **An app can be stopped at any op and go on later.** Its only input is the answers, so the host starts it again and replays them from the journal. Waiting for a yes, a long sleep, a restart and a workflow are all this one thing.
- **History costs nothing extra.** Activity, the timeline of a run and the OpenTelemetry export only read the journal.
- **Every rule has one place**, which is where the host answers an op. It doesn't matter whether an agent, a page, a schedule or another app asked. `src/host/src/ops.blood` says what each op may do, and a new one doesn't compile until it's named there.

## Rules that a change must not break

Most of them have tests, in `access_tests`, `security_tests`, `settings_tests` and `model_tests` of `src/host`.

1. **A change that may have gone through is never sent again.** It's written down before it starts. If its answer gets lost, the run ends with an unknown outcome, and whoever asked has to look before trying again.
2. **A credential goes only to the hosts that it was entered for**, also through redirects. A new version of an app that names another host doesn't get it until the owner connects it again.
3. **Apps and agents never get a stored credential.** They only hear that there is an account.
4. **Nobody reaches more by asking through someone else.** A chain of calls has the rights of whoever started it, and an app reaches only the apps that it lists. Rights are looked up at each step, so taking one away also counts for what runs already.
5. **What the owner marked always asks.** "Automatic" says yes only to what an app's author marked.
6. **`read` is enforced.** It isn't just a label on a tool.
7. **What comes from outside is data.** Nothing that a server, a catalog or a website sent gets into an app's source as code.
8. **Passwords and codes are typed by a person**, in the live browser or a form of the dashboard. A step or a request that would fill in such a field is refused.
9. **No window ever opens on the computer that Thews runs on.** Everything happens in the dashboard, so it works the same on a server.

## Decisions

**Everything is Blood.** The exceptions are a few small scripts, for what a browser offers only to JavaScript. They're written into the page, and its
policy allows exactly their hash. There are none from others.

**Builds are locked in, even where apps may start programs.** Blood can run an app's code while it compiles, before anybody could see what the
app says it needs.

**Our own linker** (`src/wasmld`). Without it we'd have to ship a second toolchain just for that step. It has to give the same bytes as LLVM's `wasm-ld`,
so any difference is a bug.

**Apps can't add libraries of their own.** Every app gets the same set, and none of it can reach the system. So a dependency is
nothing that the owner has to judge.

**An imported API is a table, not code.** A thousand operations build as fast as three, and only `app.blood` is the person's to edit.

**The browser is Helium's official release.** We never build one. Each profile has a browser process of its own, controlled over a pipe,
because a port would be open to other programs. Its only way out is a proxy inside Thews, so the rule about hosts doesn't depend on the browser.
Thews holds the cookies, so requests without a browser have the same session. It doesn't hide that it's automation.

**Blood Browser stays behind a setting** until it plays video and keeps IndexedDB. `scripts/blood-browser` tries its newest release.

**The catalog and the logos are other people's.** The catalog only says where a service is, and goes through the same import as an address that
someone pasted. The viewer's own browser loads the logos, so their service never hears from the server.

## Known gaps

These are accepted, not forgotten.

- **On the owner's own computer, apps aren't isolated from the owner.** One that starts programs can read everything, including the
  key to the credentials. On a server that others can reach, programs are off.
- **With approvals in the chat, an agent could claim a yes that it never got.** The mode where the person answers on a page is for those who mind.
- **What an app saved has no account.** An app that stores the mail of two accounts shows both to whoever may use its tools.
- **A secret in ordinary text is ordinary text.** Hiding covers the account that a request used, and input fields with names such as `password`.
- **While a person uses a profile's browser, WebSockets and shared workers of a run's page can reach any public site.** Chromium can't hold them back.
- **If the server is killed, programs that apps started go on**, with their input closed.
- **A link in an app's page can carry data out** when someone clicks it, as anywhere on the web.
- **Google doesn't promise its logo service.** It learns which services someone has apps for. `src/core/src/logo.blood` is the place to change it.
