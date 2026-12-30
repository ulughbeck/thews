// Goes before `page.js` when an agent's chat shows the page as an MCP App. Then there's no server to ask: everything goes to the
// chat's own program with JSON-RPC over `postMessage`, which passes calls on as calls of the agent's connection.
'use strict'
globalThis.chat = (boot) => {
  const waiting = new Map()
  let last = 0, started
  const input = new Promise((done) => { started = done })
  const say = (message) => parent.postMessage({ jsonrpc: '2.0', ...message }, '*')
  const ask = (method, params) => new Promise((done, fail) => { waiting.set(++last, { done, fail }); say({ id: last, method, params }) })
  addEventListener('message', ({ source, data }) => {
    if (source !== parent || data?.jsonrpc !== '2.0') return
    const asked = waiting.get(data.id)
    if (asked && !data.method) {
      waiting.delete(data.id)
      return data.error ? asked.fail(Error(data.error.message)) : asked.done(data.result)
    }
    if (data.method === 'ui/notifications/tool-input') started(data.params?.arguments ?? {})
    if (data.method === 'ui/notifications/host-context-changed') look(data.params)
    if (data.id !== undefined && data.method) say({ id: data.id, result: {} })
  })
  const look = (context) => { if (context?.theme) document.documentElement.style.colorScheme = context.theme }

  /** What one of Thews' tools says about a run, in the loader's words. */
  async function outcome(name, args) {
    const got = await ask('tools/call', { name, arguments: args })
    const o = got.structuredContent ?? JSON.parse(got.content[0].text)
    if (o.request) return { run: o.run, link: o.request.link }
    if (o.ok === true) return { value: o.value }
    if (o.ok === false || o.error) return { error: o.error ?? { code: 'failed', message: 'The call failed' } }
    return { run: o.run }
  }
  const call = (q) => outcome('call', { calls: { path: `${boot.app}.${q.tool}`, input: JSON.parse(q.input) } })
  async function live(queries) {
    const answers = []
    for (const q of queries) {
      let got = await call(q)
      for (let i = 0; got.run && !got.link && i < 5; i++) got = await outcome('resume', { run: got.run })
      if (got.link) got = { error: { code: 'denied', message: 'This needs your approval first, so a page can’t show it by itself.' } }
      answers.push({ tool: q.tool, input: q.input, value: got.value, error: got.error })
    }
    return answers
  }
  /** Nothing tells a page in a chat about changes, so it looks again when someone comes back to it, or by the clock. */
  const pause = (seconds, signal) => new Promise((done, fail) => {
    const timer = setTimeout(done, seconds * 1000)
    addEventListener('focus', done, { once: true })
    signal.addEventListener('abort', () => { clearTimeout(timer); fail(signal.reason) }, { once: true })
  })

  document.addEventListener('click', (e) => {
    const link = e.target.closest?.('a[target=_blank]')
    if (!link) return
    e.preventDefault()
    ask('ui/open-link', { url: link.href }).catch(() => {})
  })
  const opened = ask('ui/initialize', { protocolVersion: '2026-01-26', appInfo: { name: boot.app, version: '1' }, appCapabilities: {} }).then((host) => {
    look(host.hostContext)
    say({ method: 'ui/notifications/initialized', params: {} })
    new ResizeObserver(() => say({ method: 'ui/notifications/size-changed', params: { height: document.body.offsetHeight } })).observe(document.body)
  })
  return {
    sorry: 'This chat doesn’t let the page run. Open it from the dashboard of Thews instead.',
    module: async () => {
      const bytes = Uint8Array.from(atob(boot.wasm), (c) => c.charCodeAt(0))
      return new Response(new Blob([bytes]).stream().pipeThrough(new DecompressionStream('deflate'))).arrayBuffer()
    },
    // A chat that never says how the page was opened shows its start.
    path: async () => {
      await opened
      return (await Promise.race([input, new Promise((done) => setTimeout(done, 1500, {}))])).path || '/'
    },
    go: () => {},
    asset: (name) => boot.assets[name] ?? 'data:image/svg+xml,',
    call: async (q, queries) => {
      const got = await call(q)
      return got.run ? got : { ...got, live: await live(queries) }
    },
    wait: (run) => outcome('resume', { run }),
    live: async (queries, signal) => {
      const fresh = queries.filter((q) => !q.known)
      if (fresh.length) return { live: await live(fresh) }
      await pause(Math.min(...queries.map((q) => q.every || 300)), signal)
      return { live: await live(queries) }
    },
  }
}
