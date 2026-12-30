// The only JavaScript of a page. A browser can't start WebAssembly or touch a page without some, so this file does exactly
// that: it runs the page's module, applies the steps it gives (`diff.blood` lists them), tells it what happened, and carries
// its calls. Apps never write or change it, and what a module asks for is checked here like anything from outside.
'use strict'
;(() => {
  let boot = JSON.parse(document.getElementById('boot').textContent)
  const root = document.getElementById('app')
  root.kids = []
  const decoder = new TextDecoder()
  const encoder = new TextEncoder()
  const sleep = (ms) => new Promise((done) => setTimeout(done, ms))

  // ---- The module. It keeps nothing between steps: `session` is all it knows, and stays as it was when a step fails. ----

  let module, exports, path
  let session = new Uint8Array(0)
  const out = {}

  function start() {
    exports = new WebAssembly.Instance(module, {
      env: { ui_put: (kind, at, size) => { out[kind] = new Uint8Array(exports.memory.buffer, at >>> 0, size >>> 0).slice() } },
    }).exports
    exports.__wasm_call_ctors?.()
  }
  function give(bytes) {
    const at = exports.blood_alloc(bytes.length || 1, 16) >>> 0
    if (!at) throw Error('The page needs too much memory')
    new Uint8Array(exports.memory.buffer, at, bytes.length).set(bytes)
    return [at, bytes.length]
  }
  function step(what, args) {
    const input = encoder.encode(JSON.stringify({ what, now: Date.now(), ...args }))
    for (const kind in out) delete out[kind]
    try {
      if (!exports) start()
      const a = give(session), b = give(input)
      exports.ui_step(...a, ...b)
      for (const [at, size] of [a, b]) exports.blood_free(at, size || 1)
    } catch (error) {
      const where = /blood\$app_app\.(\w+?)(_[0-9a-f]{20,})?\$/.exec(error.stack)?.[1].replace(/^ui_Page_.*/, 'Page')
      complain(`This page has a mistake${where ? ` in ${where}` : ''}. Nothing was changed by it.`, error)
      exports = undefined
      return
    }
    if (out[4]) return complain(decoder.decode(out[4]))
    session = out[1]
    patch(out[2])
    follow_up(JSON.parse(decoder.decode(out[3])))
  }
  /** The page's own state, which is the first string of a session. */
  function state() {
    let at = 0, size = 0, shift = 1
    do { size += (session[at] & 127) * shift; shift *= 128 } while (session[at++] > 127)
    return JSON.parse(decoder.decode(session.subarray(at, at + size)))
  }
  const bar = document.createElement('p')
  function complain(text, error) {
    if (error) console.error(error)
    bar.className = 'broken'
    bar.setAttribute('role', 'alert')
    bar.textContent = text
    document.body.prepend(bar)
  }

  // ---- Changing the page ----

  const REFUSED = /^(script|style|link|meta|base|iframe|frame|object|embed|applet|template|portal)$/i
  const SVG = 'http://www.w3.org/2000/svg'
  let fresh = []

  function set(node, name, value) {
    if (/^(on|srcdoc|formaction|action|ping|nonce)/i.test(name)) return
    if (name === 'href' && !/^(#|https?:|mailto:)/i.test(value)) return
    if (name === 'src') {
      if (/^(assets|files)\/[^?#]+$/.test(value) && !value.includes('..')) value = carrier.asset(value)
      else if (!/^data:image\//i.test(value)) return
    }
    if (name === 'value' && node.tagName !== 'OPTION' && 'value' in node) {
      node.want = value
      if (node.value !== value) node.value = value
      if (node.tagName !== 'PROGRESS') return
    }
    if (name === 'checked' || name === 'selected') node[name] = true
    if (name === 'autofocus') fresh.push(node)
    node.setAttribute(name, value)
    if (node.tagName === 'A') node.rel = 'noopener noreferrer'
  }
  function unset(node, name) {
    if (name === 'checked' || name === 'selected') node[name] = false
    if (name === 'value') node.want = node.value = ''
    node.removeAttribute(name)
  }

  function patch(bytes) {
    const names = []
    let at = 0
    const num = () => {
      let n = 0, shift = 1, b
      do { b = bytes[at++]; n += (b & 127) * shift; shift *= 128 } while (b > 127)
      return n
    }
    const str = () => {
      const n = num()
      if (n) return names[n - 1]
      const size = num()
      const text = decoder.decode(bytes.subarray(at, (at += size)))
      names.push(text)
      return text
    }
    const own = (node, op) => {
      const name = str()
      if (op === 4) set(node, name, str())
      else if (op === 5) unset(node, name)
      else if (op === 6) { (node.on ??= new Set()).add(name); listen(name) }
      else node.on.delete(name)
    }
    const make = (up) => {
      const op = bytes[at++]
      const text = str()
      if (op === 3) return Object.assign(document.createTextNode(text), { up })
      const tag = REFUSED.test(text) ? 'span' : text
      const node = tag === 'svg' || (up.namespaceURI === SVG && up.tagName !== 'foreignObject') ? document.createElementNS(SVG, tag) : document.createElement(tag)
      Object.assign(node, { up, kids: [] })
      const later = []
      while (bytes[at]) {
        if (bytes[at] === 4 || bytes[at] === 6) {
          const op = bytes[at++]
          // A list's choice needs its options, and a number its limits.
          if (op === 4) { const name = str(), value = str(); name === 'value' ? later.push(value) : set(node, name, value) }
          else own(node, op)
        } else put(node, node.kids.length, make(node))
      }
      at++
      for (const value of later) set(node, 'value', value)
      if (tag === 'dialog') fresh.push(node)
      return node
    }
    const put = (node, i, kid) => { node.insertBefore(kid, node.kids[i] ?? null); node.kids.splice(i, 0, kid) }
    const walk = (node) => {
      const aside = []
      while (at < bytes.length) {
        const op = bytes[at++]
        if (op === 1) walk(node.kids[num()])
        else if (op === 2) return
        else if (op === 3) { const kid = node.kids[num()]; kid.data = str() }
        else if (op < 8) own(node, op)
        else if (op === 8) { const i = num(); put(node, i, make(node)) }
        else if (op === 11) { const i = num(); put(node, i, aside[num()]) }
        else {
          const [kid] = node.kids.splice(num(), 1)
          kid.remove()
          if (op === 10) aside.push(kid)
        }
      }
    }
    const active = document.activeElement
    walk(root)
    // Moving an element takes the focus away from it.
    if (active !== document.activeElement && active.isConnected) active.focus({ preventScroll: true })
    for (const node of fresh) if (node.isConnected) node.tagName === 'DIALOG' ? node.showModal() : node.focus()
    fresh = []
  }

  // ---- What people do ----

  const heard = new Set()
  function listen(name) {
    const type = name.startsWith('key:') ? 'keydown' : name
    if (heard.has(type)) return
    heard.add(type)
    root.addEventListener(type, hear, true)
    if (type === 'drop') root.addEventListener('dragover', (e) => e.preventDefault())
  }
  async function hear(e) {
    const mods = ['Control', 'Alt', 'Meta'].filter((m) => e.getModifierState?.(m)).map((m) => `${m}+`).join('')
    const name = e.type === 'keydown' ? `key:${mods}${e.key}` : e.type
    let node = e.target
    while (node && !node.on?.has(name)) node = node === root ? null : node.up
    if (!node || e.isComposing) return
    if (e.type !== 'click' || e.target.closest?.('a')) if (!/^(input|change|focus|blur)$/.test(e.type)) e.preventDefault()
    const box = e.type === 'click' ? node.getBoundingClientRect() : undefined
    const event = { kind: name, value: String(e.target.value ?? ''), checked: !!e.target.checked, key: e.key ?? '' }
    if (box?.width) Object.assign(event, { x: (e.clientX - box.x) / box.width, y: (e.clientY - box.y) / box.height })
    if (e.type === 'submit') event.form = fields(e.target)
    if (e.target.type === 'file' || e.dataTransfer?.files.length) event.files = await Promise.all(Array.from(e.target.files ?? e.dataTransfer.files, read))
    event.path = []
    for (let n = node; n !== root; n = n.up) event.path.unshift(n.up.kids.indexOf(n))
    step('Event', { event })
    // The page decides what a field that it watches says, also when it didn't take the change.
    if (e.target.want !== undefined && e.target.on && e.target.value !== e.target.want) e.target.value = e.target.want
    if (e.type === 'change' && e.target.type === 'checkbox') e.target.checked = e.target.hasAttribute('checked')
    if (e.type === 'change' && e.target.tagName === 'SELECT') for (const o of e.target.options) if (o.hasAttribute('selected')) o.selected = true
  }
  function fields(form) {
    const all = {}
    for (const f of form.elements) {
      if (!f.name || f.type === 'file' || (f.type === 'radio' && !f.checked)) continue
      if (f.type === 'checkbox') all[f.name] = f.checked
      else if (f.type === 'number' || f.type === 'range') { if (f.value !== '') all[f.name] = Number(f.value) }
      else all[f.name] = f.value
    }
    return all
  }
  const read = (file) => new Promise((done, fail) => {
    const reader = new FileReader()
    reader.onload = () => done({ name: file.name, kind: file.type, size: file.size, base64: reader.result.slice(reader.result.indexOf(',') + 1) })
    reader.onerror = () => fail(reader.error)
    reader.readAsDataURL(file)
  })
  root.addEventListener('submit', (e) => e.preventDefault())

  // ---- What a step asks for ----

  const timers = new Map()
  const queue = []
  let watched = '[]', known = new Set(), turn = 0, stop = new AbortController(), sending = 0

  function follow_up({ live, calls, timers: waits, go, again }) {
    for (const t of waits) {
      clearTimeout(timers.get(t.name))
      timers.set(t.name, setTimeout(() => step('Time', { name: t.name }), t.ms))
    }
    if (go != null && go !== path) { path = go; carrier.go(go) }
    const next = JSON.stringify(live)
    if (next !== watched || again) {
      const keys = new Set(live.map(key))
      known = new Set(again ? [] : [...known].filter((k) => keys.has(k)))
      const typing = watched !== '[]' && !again
      watched = next
      if (!sending) follow(typing ? 120 : 0)
    }
    queue.push(...calls)
    if (calls.length && !sending) send()
  }
  const key = (q) => `${q.tool} ${q.input}`
  const asked = () => JSON.parse(watched).map((q) => ({ ...q, known: known.has(key(q)) }))
  const take = (live) => { for (const q of live) known.add(key(q)) }

  /** Keeps the live queries up to date, one request after another, until something else has to be asked. */
  async function follow(wait = 0) {
    const mine = ++turn
    stop.abort()
    if (wait) await sleep(wait)
    let offline = false, pause = 1000
    while (mine === turn) {
      if (document.hidden) await new Promise((done) => document.addEventListener('visibilitychange', done, { once: true }))
      if (mine !== turn) return
      stop = new AbortController()
      try {
        const got = await carrier.live(asked(), stop.signal)
        if (mine !== turn) return
        if (got.reload) return await renew()
        if (got.gone) return complain(got.gone)
        take(got.live)
        if (got.live.length || offline) step('Live', { live: got.live })
        offline = false
        pause = 1000
      } catch (error) {
        if (mine !== turn) return
        if (!offline) step('Offline', { offline: true })
        offline = true
        await sleep(pause)
        pause = Math.min(pause * 2, 30000)
      }
    }
  }
  /** Calls go out in the order in which they were made. One that takes long, or waits for the owner, doesn't hold up others. */
  async function send() {
    sending = 1
    turn++
    stop.abort()
    while (queue.length) {
      const call = queue.shift()
      const got = await carrier.call(call, asked()).catch(lost)
      if (got.run) later(call, got)
      else settle(call, got)
    }
    sending = 0
    follow()
  }
  async function later(call, got) {
    let shown
    while (got.run) {
      if (got.link && got.link !== shown) step('Call', { id: call.id, link: (shown = got.link) })
      const asked = Date.now()
      got = await carrier.wait(got.run, got.link).catch(() => got)
      if (got.run && Date.now() - asked < 1000) await sleep(3000)
    }
    settle(call, got)
  }
  function settle(call, { value, error, live = [] }) {
    take(live)
    step('Call', { id: call.id, value, error, live })
  }
  const lost = () => ({ error: { code: 'outcome_unknown', message: 'The connection was lost, so this may have gone through. Look before you try again.' } })
  addEventListener('beforeunload', (e) => { if (sending) e.preventDefault() })

  // ---- The carrier: the server that this page came from, or the chat that shows it (`chat.js`). ----

  function server() {
    const base = location.pathname.replace(/[^/]*$/, '')
    const post = async (what, body, signal) => {
      const res = await fetch(base + what, { method: 'POST', body: JSON.stringify(body), credentials: 'omit', signal })
      if (!res.ok) throw Error(`The server answered ${res.status}`)
      return res.json()
    }
    const get = (what) => fetch(base + what, { credentials: 'omit' })
    const here = () => decodeURI(location.hash.slice(1)) || '/'
    // The window around it shows where the page is in its own address.
    addEventListener('hashchange', () => { parent.postMessage(location.hash || '#', '*'); if (here() !== path) { path = here(); step('Go', { path }) } })
    return {
      module: () => get(boot.module).then((res) => res.arrayBuffer()),
      document: () => get('').then((res) => res.text()),
      path: here,
      go: (to) => { location.hash = to },
      asset: (name) => base + name.split('/').map(encodeURIComponent).join('/'),
      live: (live, signal) => post('live', { version: boot.version, live }, signal),
      call: ({ tool, input }, live) => post('call', { tool, input, live, touched: !!navigator.userActivation?.hasBeenActive }),
      wait: (run, link = '') => post('wait', { run, link }),
    }
  }

  const carrier = globalThis.chat?.(boot) ?? server()
  /** Starts the page, or a new version of it, with the state that the old one had if it still fits. */
  async function open(state, at) {
    module = await WebAssembly.compile(await carrier.module())
    exports = undefined
    session = new Uint8Array(0)
    root.replaceChildren()
    root.kids = []
    path = at
    watched = '[]'
    known = new Set()
    step('Open', { path, state })
    if (watched === '[]') follow()
  }
  /** Another version of the app is there. Its page takes over without a reload, unless the loader itself has changed. */
  async function renew() {
    const next = new DOMParser().parseFromString(await carrier.document(), 'text/html')
    const script = (doc) => doc.scripts[doc.scripts.length - 1].textContent
    if (script(next) !== script(document)) return location.reload()
    boot = JSON.parse(next.getElementById('boot').textContent)
    for (const part of ['title', 'style']) document.querySelector(part).textContent = next.querySelector(part).textContent
    await open(state(), path)
  }
  Promise.resolve(carrier.path()).then((at) => open(null, at)).catch((error) => complain(carrier.sorry ?? 'This page couldn’t start. Reload it, or open it from the dashboard again.', error))
})()
