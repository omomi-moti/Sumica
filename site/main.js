// Sumica のホームページ。外部ライブラリは使わない
const $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)]
const calm = matchMedia('(prefers-reduced-motion: reduce)').matches
const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v)), mix = (a, b, t) => a + (b - a) * t
const smooth = (a, b, v) => { const t = clamp((v - a) / (b - a)); return t * t * (3 - 2 * t) }
const wait = ms => new Promise(r => setTimeout(r, ms))
const cache = new Map()
const fetchImage = src => { const i = new Image(); i.src = src; return i.decode().then(() => i) }
// 電波が途切れて読めなかった画像は、少し待ってもう一度だけ読む
const load = src => { if (!cache.has(src)) cache.set(src, fetchImage(src).catch(() => wait(800).then(() => fetchImage(src))).catch(e => { cache.delete(src); throw e })); return cache.get(src) }
const onSeen = (el, near, seen) => new IntersectionObserver(es => es.forEach(e => seen(e.isIntersecting)), { rootMargin: near }).observe(el)

// ───────── 空。アプリの Sky と同じ色を、ページの進みに合わせて塗る
const hex = h => [h >> 16, h >> 8 & 255, h & 255]
const skies = [[0, 0x0F1636, 0x323B70, 1], [5, 0x33407A, 0xA98BA8, .7], [6.5, 0x86B2DA, 0xFFD6B0, .1], [8.5, 0x9ECDE8, 0xFDECD2, 0], [12, 0x93CBEA, 0xEBF6F3, 0],
  [15, 0x9CCBE2, 0xFDEBCB, 0], [17.2, 0x7286C2, 0xFFA873, .15], [18.4, 0x3A4080, 0xDC7C86, .6], [20, 0x151C46, 0x434A88, 1], [24, 0x0F1636, 0x323B70, 1]]
  .map(([h, t, b, n]) => ({ h, top: hex(t), bottom: hex(b), night: n }))
const blend = (a, b, t) => ({ top: a.top.map((v, i) => mix(v, b.top[i], t)), bottom: a.bottom.map((v, i) => mix(v, b.bottom[i], t)), night: mix(a.night, b.night, t) })
const skyAt = h => { const i = Math.max(0, skies.findLastIndex(s => s.h <= h)), a = skies[i], b = skies[i + 1] ?? a; return blend(a, b, b === a ? 0 : (h - a.h) / (b.h - a.h)) }
const paper = { top: hex(0xF3EEE3), bottom: hex(0xF3EEE3), night: 0 }, warm = { top: hex(0xFFC45C), bottom: hex(0xFFC45C), night: 0 }
const hours = { morning: 7.6, day: 12, evening: 17.4, night: 21 }
const now = new Date(), hourNow = now.getHours() + now.getMinutes() / 60
// アプリの曲と同じ区切り
let time = hourNow >= 5 && hourNow < 10 ? 'morning' : hourNow >= 10 && hourNow < 16 ? 'day' : hourNow >= 16 && hourNow < 19 ? 'evening' : 'night'
let mood = 'evening', dayValue = 0, shown = null
const root = document.documentElement.style, theme = $('meta[name=theme-color]'), sections = $$('main > section'), stars = $('.stars')
const skyOf = s => { switch (s.dataset.sky) {
  case 'now': return skyAt(hours[time]); case 'music': return skyAt(hours[mood]); case 'paper': return paper; case 'warm': return warm
  case 'days': return skyAt(10); default: return skyAt(+s.dataset.sky) } }
const rgb = c => `rgb(${c.map(Math.round).join()})`
let boxes = []
const measure = () => { boxes = sections.map(s => { const r = s.getBoundingClientRect(); return { s, top: r.top + scrollY, h: r.height } }); drawStars() }
function targetSky() { // 境目の前後で半分ずつ混ぜ、つなぎ目をなくす
  const line = scrollY + innerHeight * .5, zone = innerHeight * .5
  for (let i = 1; i < boxes.length; i++) { const d = line - boxes[i].top; if (Math.abs(d) < zone / 2) return blend(skyOf(boxes[i - 1].s), skyOf(boxes[i].s), smooth(-zone / 2, zone / 2, d)) }
  return skyOf(boxes[Math.max(0, boxes.findLastIndex(b => b.top <= line))].s)
}
function paintSky(dt) {
  const want = targetSky(); shown = shown ? blend(shown, want, calm ? 1 : 1 - Math.exp(-dt * 7)) : want
  root.setProperty('--top', rgb(shown.top)); root.setProperty('--bottom', rgb(shown.bottom)); root.setProperty('--stars', shown.night > .5 ? (shown.night - .5) * 1.4 : 0)
  // 文字は、いま見えている空の明るさで白か墨に分ける
  const lum = (shown.top[0] + shown.bottom[0]) * .15 + (shown.top[1] + shown.bottom[1]) * .295 + (shown.top[2] + shown.bottom[2]) * .055
  root.setProperty('--text', lum < 142 ? '#fff' : '#24313B'); theme.content = rgb(shown.top)
}
function drawStars() {
  const w = stars.width = innerWidth, h = stars.height = stars.clientHeight || innerHeight, c = stars.getContext('2d'); c.fillStyle = '#fff'
  let s = 7; const r = () => (s = s * 16807 % 2147483647) / 2147483647
  for (let i = 0; i < 90; i++) { c.globalAlpha = .3 + r() * .7; c.beginPath(); c.arc(r() * w, r() ** 1.6 * h * .8, .6 + r() * 1.1, 0, 7); c.fill() }
}

// ───────── こすって掃除する部屋
const room = $('#room'), clean = $('.clean', room), dirt = $('.dirt', room), swap = $('.swap', room), dust = $('.dust', room), cursor = $('.broom-cursor', room)
const N = innerWidth < 821 ? 1000 : 1600, H = Math.round(N * 1566 / 1600)
for (const c of [dirt, swap]) { c.width = N; c.height = H }
const mask = new OffscreenCanvas(N, H), mctx = mask.getContext('2d'), dctx = dirt.getContext('2d'), G = 40
let dirtyImg, cells, done = false, auto = false, last = null, tilt = 0, dirtDirty = false, touched = false
const brush = N * .085, stamp = new OffscreenCanvas(brush * 2, brush * 2)
{ const c = stamp.getContext('2d'), g = c.createRadialGradient(brush, brush, 0, brush, brush, brush); g.addColorStop(0, '#000'); g.addColorStop(.55, '#000d'); g.addColorStop(1, '#0000'); c.fillStyle = g; c.fillRect(0, 0, brush * 2, brush * 2) }
function compose() { dctx.globalCompositeOperation = 'source-over'; dctx.clearRect(0, 0, N, H); if (!dirtyImg) return; dctx.drawImage(dirtyImg, 0, 0, N, H); dctx.globalCompositeOperation = 'destination-out'; dctx.drawImage(mask, 0, 0) }
function resetCells() { // 部屋が写っているマスだけを数える
  const c = new OffscreenCanvas(G, G).getContext('2d'); c.drawImage(dirtyImg, 0, 0, G, G); const d = c.getImageData(0, 0, G, G).data
  cells = Array.from({ length: G * G }, (_, i) => d[i * 4 + 3] > 235 ? 1 : 0); cells.total = cells.reduce((a, b) => a + b, 0) }
function wipeTo(x, y) {
  const from = last ?? { x, y }, n = Math.max(1, Math.ceil(Math.hypot(x - from.x, y - from.y) * N / (brush * .3)))
  for (let i = 1; i <= n; i++) mctx.drawImage(stamp, mix(from.x, x, i / n) * N - brush, mix(from.y, y, i / n) * H - brush)
  for (let i = 0; i <= n; i += 2) { const px = mix(from.x, x, i / n) * G, py = mix(from.y, y, i / n) * G, r = G * .062
    for (let cy = Math.floor(py - r); cy <= py + r; cy++) for (let cx = Math.floor(px - r); cx <= px + r; cx++) { const k = cy * G + cx
      if (cx >= 0 && cy >= 0 && cx < G && cy < G && cells[k]) { cells[k] = 0; if (!calm && Math.random() < .75) puff((cx + .5) / G, (cy + .5) / G, x - from.x) } } }
  last = { x, y }; dirtDirty = true
  if (!done && cells.reduce((a, b) => a + b, 0) < cells.total * .36) finish()
}
const bits = []
const puff = (x, y, vx) => bits.push({ x, y, vx: vx * 1.6 + (Math.random() - .5) * .25, vy: -.12 - Math.random() * .3, r: 2 + Math.random() * 4, life: 1, c: ['#8d8377', '#b9ab97', '#6f6a63'][Math.random() * 3 | 0] })
const twinkle = (x, y, r) => bits.push({ x, y, vx: 0, vy: -.03, r, life: 1, star: true, delay: Math.random() * .6, c: Math.random() < .5 ? '#fff' : '#FFD983' })
function drawBits(dt) {
  if (!bits.length && !dust.busy) return
  const w = dust.width = Math.round(dust.clientWidth), h = dust.height = Math.round(dust.clientHeight), c = dust.getContext('2d'), ox = w * .12 / 1.24, k = w / 1.24, kh = h / 1.24, oy = h * .12 / 1.24
  dust.busy = bits.length > 0
  for (let i = bits.length; i--;) { const b = bits[i]; if (b.delay > 0) { b.delay -= dt; continue }
    b.life -= dt * (b.star ? 1.1 : 1.5); if (b.life <= 0) { bits.splice(i, 1); continue }
    b.x += b.vx * dt; b.y += b.vy * dt; if (!b.star) b.vy += dt * .9
    const x = ox + b.x * k, y = oy + b.y * kh; c.fillStyle = b.c; c.globalAlpha = b.star ? 1 : b.life
    if (b.star) { const r = b.r * Math.sin(b.life * Math.PI), q = r * .16; c.beginPath(); c.moveTo(x, y - r); c.quadraticCurveTo(x + q, y - q, x + r, y); c.quadraticCurveTo(x + q, y + q, x, y + r); c.quadraticCurveTo(x - q, y + q, x - r, y); c.quadraticCurveTo(x - q, y - q, x, y - r); c.fill() }
    else { c.beginPath(); c.arc(x, y, b.r * b.life, 0, 7); c.fill() } }
}
const status = $('.status'), sweepBtn = $('#sweep')
async function finish() {
  done = true; if (!calm) for (let i = 0; i < 26; i++) twinkle(.08 + Math.random() * .84, .06 + Math.random() * .8, 10 + Math.random() * 20)
  dirt.style.transition = 'opacity .7s'; dirt.style.opacity = 0
  status.textContent = 'きれいになりました。猫も満足そうです'; sweepBtn.textContent = 'もう一度散らかす'; sweepBtn.disabled = false
}
function mess() {
  done = false; auto = false; last = null; mctx.clearRect(0, 0, N, H); resetCells(); compose(); dirt.style.transition = 'opacity 1.2s'; dirt.style.opacity = 1
  status.textContent = '1週間たちました。またどうぞ'; sweepBtn.textContent = 'ほうきに任せる'; sweepBtn.disabled = false
}
const place = (x, y, vx) => { tilt = mix(tilt, clamp(vx * 900, -34, 34), .22); const w = room.clientWidth, h = room.clientHeight, bw = cursor.clientWidth, bh = cursor.clientHeight
  cursor.style.transform = `translate(${x * w - bw / 2}px,${y * h - bh * .86}px) rotate(${tilt}deg)` }
// 部屋の床に沿って、ほうきを動かす
const route = t => { const rows = 5, r = Math.min(rows - 1, Math.floor(t * rows)), u = t * rows - r, k = r % 2 ? 1 - u : u, y = .16 + r * .155; const left = [.44, .2, .08, .06, .2][r], right = [.92, .93, .9, .76, .62][r]; return [mix(left, right, k), y + Math.sin(u * Math.PI * 5) * .045 + (r === 0 ? .05 : 0)] }
let autoRun = 0
async function drive(ms, path) { const id = ++autoRun, t0 = performance.now(); let p = path(0); last = { x: p[0], y: p[1] }; cursor.classList.add('on')
  while (id === autoRun && !done) { const t = (performance.now() - t0) / ms; if (t >= 1) break; const q = path(t); place(q[0], q[1], q[0] - p[0]); wipeTo(q[0], q[1]); p = q; await new Promise(requestAnimationFrame) }
  if (id === autoRun) { last = null; cursor.classList.remove('on') } return id === autoRun }
sweepBtn.onclick = async () => { if (done) return mess(); if (!cells) return; touched = true; sweepBtn.disabled = true; if (calm) return finish(); auto = true; if (await drive(4600, route) && !done) finish(); auto = false }
const at = e => { const r = room.getBoundingClientRect(); return [(e.clientX - r.left) / r.width, (e.clientY - r.top) / r.height] }
room.addEventListener('pointermove', e => { if (auto || !cells) return; const [x, y] = at(e); if (!touched) { touched = true; autoRun++; last = null }
  cursor.classList.add('on'); place(x, y, last ? x - last.x : 0); if (done) last = { x, y }; else wipeTo(x, y) })
room.addEventListener('pointerdown', e => { if (auto || !cells) return; touched = true; autoRun++; last = null; const [x, y] = at(e); cursor.classList.add('on'); place(x, y, 0); if (!done) wipeTo(x, y) })
for (const n of ['pointerleave', 'pointercancel', 'pointerup']) room.addEventListener(n, e => { if (auto) return; if (n === 'pointerup' && e.pointerType === 'mouse') return; last = null; cursor.classList.remove('on') })
let timeRun = 0
async function setTime(t, first) {
  const id = ++timeRun; const [c, d] = await Promise.all([load(`img/hero-${t}-clean.avif`), load(`img/hero-${t}-dirty.avif`)]); if (id !== timeRun) return
  if (!first) { // いまの見た目を写してから差し替え、ゆっくり溶かす
    const s = swap.getContext('2d'); s.clearRect(0, 0, N, H); s.drawImage(clean, 0, 0, N, H); if (!done) s.drawImage(dirt, 0, 0); swap.style.transition = 'none'; swap.style.opacity = 1; swap.offsetWidth; swap.style.transition = 'opacity .9s'; swap.style.opacity = 0 }
  time = t; clean.src = c.src; dirtyImg = d; if (!cells) resetCells(); compose()
}
const pick = $(`input[value=${time}]`); pick.checked = true
$$('input[name=time]').forEach(i => i.onchange = () => setTime(i.value))
setTime(time, true).then(async () => { if (calm || scrollY > 200) return; await wait(900); if (touched) return
  // こすれることが伝わるように、最初にひと掃きだけ見せる
  drive(1500, t => [mix(.3, .72, t), .5 + Math.sin(t * Math.PI * 3) * .07]) })

// ───────── 心当たり。読んでいる行に合わせて、部屋の写真を替える
const lines = $$('.why-lines p'), scenes = $$('.why-view img')
const lineWatch = new IntersectionObserver(es => es.forEach(e => { if (!e.isIntersecting) return; const i = lines.indexOf(e.target); lines.forEach((l, k) => l.classList.toggle('lit', k === i)); scenes.forEach((m, k) => m.classList.toggle('on', k === i)) }), { rootMargin: '-46% 0px -46% 0px' })
lines.forEach(l => lineWatch.observe(l))

// ───────── 日ごとに汚れる
const days = $('#days'), dcan = $('.days-room'), dc = dcan.getContext('2d'), num = $('.days-num span'), cap = $('.days-cap'), range = $('.ruler input'), sun = $('.sun')
const stops = [0, 1, 2, 3, 4, 5, 7], caps = ['掃除したての部屋です。', 'まだ平気。机が少しくすんだくらいです。', '机に、カップと本が居座りはじめました。', 'ベッドの足もとに、シャツが1枚。', '服が、もう1枚。', '読みかけの本まで増えました。', 'だんだん、見覚えのある景色になってきました。', '汚れの見た目は、このあたりで止まります。責めたいわけではないので。']
let dayImgs = null, dayDrawn = -1, dayLabel = 0, dragging = false
if (innerWidth < 821) { dcan.width = 1000; dcan.height = 979 }
onSeen(days, '100% 0px', async s => { if (s && !dayImgs) { dayImgs = []; dayImgs = await Promise.all(stops.map(d => load(`img/days-${d}.avif`))); dayDrawn = -1 } })
function drawDay(v) {
  const n = Math.min(7, Math.floor(v + .06)); if (n !== dayLabel) { dayLabel = n; num.textContent = n; cap.textContent = caps[n] }
  if (!dayImgs?.length || Math.abs(v - dayDrawn) < .002) return; dayDrawn = v
  const i = Math.max(0, Math.min(stops.length - 2, stops.findLastIndex(s => s <= v))), t = (v - stops[i]) / (stops[i + 1] - stops[i]), w = dcan.width, h = dcan.height
  dc.globalCompositeOperation = 'copy'; dc.globalAlpha = 1 - t; dc.drawImage(dayImgs[i], 0, 0, w, h); if (t > 0) { dc.globalCompositeOperation = 'lighter'; dc.globalAlpha = t; dc.drawImage(dayImgs[i + 1], 0, 0, w, h) }
}
const dayBox = () => boxes.find(b => b.s === days)
function tickDays(dt) {
  const b = dayBox(), y = scrollY - b.top; if (!calm) { if (y < -innerHeight || y > b.h) return
    const p = clamp((y - innerHeight * .15) / (b.h - innerHeight * 1.5)); dayValue = mix(dayValue, p * 7, 1 - Math.exp(-dt * 9)); if (Math.abs(dayValue - p * 7) < .003) dayValue = p * 7
    if (!dragging) range.value = dayValue }
  drawDay(dayValue)
  // 1日ごとに、太陽が部屋の後ろを渡る
  const t = dayValue % 1, x = t * 1.3 - .15, w = innerWidth; sun.style.transform = `translate(${x * w - 60}px,${(.62 - Math.sin(clamp(t) * Math.PI) * .52) * innerHeight}px)`; sun.style.opacity = Math.sin(t * Math.PI) ** .5 || 0
}
range.oninput = () => { if (calm) { dayValue = +range.value; return } const b = dayBox(); dragging = true; scrollTo(0, b.top + innerHeight * .15 + range.value / 7 * (b.h - innerHeight * 1.5)) }
range.onchange = () => dragging = false

// ───────── 今日の問い（文言はアプリと同じ）
const areas = { desk: ['机まわり', ['コップを1つ片付ける', 'いらない紙を1枚捨てる', 'ペンを元の場所に戻す']], floor: ['床', ['床の服を1枚拾う', 'カバンを元の場所に戻す', '床をひと拭きする']], bed: ['ベッドまわり', ['枕の位置を直す', '枕元の物を1つ片付ける', '布団をめくって風を通す']],
  kitchen: ['キッチン', ['コップを1つ洗う', 'コンロをひと拭きする', '排水口のごみを捨てる']], bath: ['風呂', ['ボトルの底を洗い流す', '鏡をひと拭きする', '排水口の髪の毛を取る']], toilet: ['トイレ', ['ペーパーを補充する', '便座をひと拭きする', '床をひと拭きする']] }
const view = $('#view'), card = $('#card'), group = $('.areas'); let area = 'kitchen', task = 0
const say = (small, big, buttons) => { card.replaceChildren(); const p = document.createElement('p'); if (small) { const s = document.createElement('small'); s.textContent = small; p.append(s) } const b = document.createElement('strong'); b.textContent = big; p.append(b); const r = document.createElement('div'); r.className = 'row'
  buttons.forEach(([t, f, pri]) => { const x = document.createElement('button'); x.textContent = t; x.onclick = () => { f(); $('button', card)?.focus({ preventScroll: true }) }; if (pri) x.className = 'pri'; r.append(x) }); card.append(p, r) }
const again = ['ほかの場所を見る', () => { const k = Object.keys(areas); ask(k[(k.indexOf(area) + 1) % k.length]) }]
const suggest = () => say('まずはこれだけ', areas[area][1][task], [['ほかの案を見る', () => { task = (task + 1) % 3; suggest() }], ['掃除を始める', () => { view.classList.add('wiped'); say('', `${areas[area][0]}がきれいになりました`, [again]) }, true]])
async function ask(k) {
  area = k; task = 0; $$('button', group).forEach(b => b.setAttribute('aria-pressed', b.dataset.k === k)); const [a, b] = $$('img', view)
  say('今日の1か所', `${areas[k][0]}は片付いていますか？`, [['まだ', suggest], ['片付いている', () => { view.classList.add('wiped'); say('今日はこれで終わりです', `${areas[k][0]}をきれいな状態に戻しました`, [again]) }, true]])
  await Promise.all([load(`img/area-${k}-clean.avif`), load(`img/area-${k}-dirty.avif`)]); if (area !== k) return
  view.classList.add('fast'); view.classList.remove('wiped'); a.src = `img/area-${k}-clean.avif`; b.src = `img/area-${k}-dirty.avif`; b.alt = `汚れた${areas[k][0]}`; b.offsetWidth; view.classList.remove('fast')
}
for (const k in areas) { const b = document.createElement('button'); b.textContent = areas[k][0]; b.dataset.k = k; b.onclick = () => ask(k); group.append(b) }
onSeen($('#ask'), '60% 0px', s => { if (s && !card.children.length) ask('kitchen') })

// ───────── 掃除中の動画
const film = $('#film'), filmBtn = $('.film-btn'); let held = calm
const filmState = () => { filmBtn.classList.toggle('play', film.paused); filmBtn.ariaLabel = film.paused ? '動画を再生する' : '動画を止める' }
film.onplay = film.onpause = filmState; filmBtn.onclick = () => { held = !film.paused; film.paused ? film.play() : film.pause() }
onSeen(film, '0px', s => { if (s && !held) film.play().catch(filmState); else if (!s) film.pause() }); filmState()

// ───────── 回せる部屋
const turn = $('.turn'), tc = $('canvas', turn).getContext('2d'), frames = []; let yaw = 0, spin = 0, grab = null, turnDrawn = -1, turnSeen = false, turnUsed = false
onSeen(turn, '80% 0px', async s => { if (s && !frames.length) { frames.push(null); const first = await load('img/turn-00.avif'); frames[0] = first; turnDrawn = -1
  for (let k = 8; k >= 1; k /= 2) await Promise.all(Array.from({ length: 48 / k }, (_, i) => i * k).map(async i => { frames[i] ??= await load(`img/turn-${String(i).padStart(2, '0')}.avif`) })) } })
onSeen(turn, '-20% 0px', s => { turnSeen = s; if (s && !turnUsed && !calm) spin = .5 })
function tickTurn(dt) {
  if (!grab) { if (turnUsed) spin *= Math.exp(-dt * 2.6); else if (turnSeen && !calm) spin = 7; else spin = 0; yaw += spin * dt }
  const n = ((Math.round(yaw) % 48) + 48) % 48; if (n === turnDrawn) return
  let f = frames[n]; if (!f) for (let d = 1; d < 24 && !f; d++) f = frames[(n + d) % 48] ?? frames[(n - d + 48) % 48]
  if (!f) return; tc.clearRect(0, 0, 900, 818); tc.drawImage(f, 0, 0); if (frames[n]) turnDrawn = n; turn.ariaValueNow = Math.round(n * 7.5) }
const use = () => { turnUsed = true; turn.classList.add('used') }
turn.onpointerdown = e => { use(); grab = { x: e.clientX, y: yaw, t: performance.now() }; spin = 0; turn.setPointerCapture(e.pointerId) }
turn.onpointermove = e => { if (!grab) return; const nextYaw = grab.y - (e.clientX - grab.x) / turn.clientWidth * 44, t = performance.now(); spin = mix(spin, (nextYaw - yaw) / Math.max(.008, (t - grab.t) / 1000), .4); grab.t = t; yaw = nextYaw }
turn.onpointerup = turn.onpointercancel = () => { if (grab && performance.now() - grab.t > 80) spin = 0; spin = clamp(spin, -60, 60); grab = null }
turn.onkeydown = e => { const d = { ArrowLeft: -1, ArrowRight: 1 }[e.key]; if (d) { e.preventDefault(); use(); spin = 0; yaw = Math.round(yaw) + d } }

// ───────── 曲
const player = new Audio(), songs = $$('.songs button'), mimg = $('.music-room img'), wave = $('.wave'); player.loop = true; player.preload = 'none'
let ears = null, analyser, levels
async function setMood(m) { mood = m; const src = `img/hero-${m}-clean.avif`; await load(src); if (mood !== m || mimg.src.endsWith(src)) return; mimg.style.opacity = .0; await wait(calm ? 0 : 260); mimg.src = src; mimg.style.opacity = 1 }
songs.forEach(b => { b.setAttribute('aria-pressed', false); b.onclick = async () => {
  const m = b.dataset.mood, same = player.dataset.mood === m && !player.paused; songs.forEach(x => x.setAttribute('aria-pressed', false)); if (same) return player.pause()
  if (!ears) { ears = new AudioContext(); analyser = ears.createAnalyser(); analyser.fftSize = 256; levels = new Uint8Array(128); ears.createMediaElementSource(player).connect(analyser); analyser.connect(ears.destination) } ears.resume()
  if (player.dataset.mood !== m) { player.dataset.mood = m; player.src = `audio/${m}.m4a` } b.setAttribute('aria-pressed', true); setMood(m); try { await player.play() } catch { b.setAttribute('aria-pressed', false) } } })
document.addEventListener('visibilitychange', () => { if (document.hidden) { player.pause(); songs.forEach(x => x.setAttribute('aria-pressed', false)) } })
let quiet = true
function drawWave() { // 部屋のまわりに、鳴っている音の高さと強さを並べる
  if (player.paused && quiet) return; const w = wave.width = wave.clientWidth, h = wave.height = wave.clientHeight, c = wave.getContext('2d'); let sum = 0; if (analyser) analyser.getByteFrequencyData(levels)
  const n = 72; c.fillStyle = '#FFE2A0'
  for (let i = 0; i < n; i++) { const a = i / n * Math.PI * 2 - Math.PI / 2, k = Math.min(i, n - i), v = levels[3 + k * 2] / 255; sum += v; if (v < .03) continue; const rx = w * .475, ry = h * .455, r = 1.5 + v * w * .013; c.globalAlpha = .25 + v * .75; c.beginPath(); c.arc(w / 2 + Math.cos(a) * rx * (1 + v * .05), h / 2 + Math.sin(a) * ry * (1 + v * .05), r, 0, 7); c.fill() }
  quiet = player.paused && sum < .1 }

// ───────── ごみの日
const gcan = $('.garage-room'), gc = gcan.getContext('2d'), steps = $$('.steps button'); let gRun = 0, gUsed = false, gLoaded = false, gStep = -1
const go = Array.from({ length: 16 }, (_, i) => `img/garage-go-${String(i).padStart(2, '0')}.avif`)
const gdraw = async src => { const i = await load(src); gc.globalCompositeOperation = 'copy'; gc.globalAlpha = 1; gc.drawImage(i, 0, 0, 1200, 1188) }
async function gfade(src) { const i = await load(src), from = new OffscreenCanvas(1200, 1188); from.getContext('2d').drawImage(gcan, 0, 0); const id = gRun, t0 = performance.now(); for (let t = 0; t < 1 && id === gRun;) { t = calm ? 1 : Math.min(1, (performance.now() - t0) / 500); gc.globalCompositeOperation = 'copy'; gc.globalAlpha = 1 - t; gc.drawImage(from, 0, 0); gc.globalCompositeOperation = 'lighter'; gc.globalAlpha = t; gc.drawImage(i, 0, 0, 1200, 1188); if (t < 1) await new Promise(requestAnimationFrame) } }
async function step(n) { const id = ++gRun; gStep = n; steps.forEach((b, i) => i === n ? b.setAttribute('aria-current', 'step') : b.removeAttribute('aria-current'))
  if (n === 0) await gfade('img/garage-full.avif'); if (n === 1) await gfade('img/garage-bagged.avif')
  if (n === 2) { const imgs = calm ? [] : await Promise.all(go.map(load)); for (const i of imgs) { if (id !== gRun) return; gc.globalCompositeOperation = 'copy'; gc.globalAlpha = 1; gc.drawImage(i, 0, 0, 1200, 1188); await wait(110) } if (id === gRun) await gfade('img/garage-empty.avif') } return id === gRun }
steps.forEach((b, i) => b.onclick = () => { gUsed = true; step(i) })
onSeen(gcan, '60% 0px', s => { if (s && !gLoaded) { gLoaded = true; gdraw('img/garage-full.avif'); steps[0].setAttribute('aria-current', 'step'); go.forEach(load) } })
let gSeen = false; onSeen(gcan, '-25% 0px', async s => { gSeen = s; if (!s || gUsed || calm || gStep > 0) return; for (const [n, ms] of [[1, 1700], [2, 2600]]) { await wait(ms); if (!gSeen || gUsed) return; await step(n) } })

// ───────── ないもの。大きなほうきが、言葉を掃き出す
const nots = $('.nots'), words = $$('.nots li'), big = $('.big-broom'), end = $('.nots-end')
let spots = []
function layoutWords() { if (calm) return; const w = innerWidth, h = innerHeight, sp = w < 821, p = sp ? [[.05, .17], [.3, .27], [.07, .38], [.62, .47], [.1, .56], [.24, .67], [.7, .78]] : [[.06, .2], [.52, .18], [.2, .37], [.76, .4], [.05, .57], [.55, .62], [.3, .78]]
  spots = words.map((el, i) => ({ el, w: el.offsetWidth, x: Math.min(p[i][0] * w, w - el.offsetWidth - 16), y: p[i][1] * h, r: [-2, 3, 1.5, -4, 2.5, -1.5, 5][i] })) }
let sweepNow = 0
function tickNots(dt) { const b = boxes.find(b => b.s === nots), y = scrollY - b.top; if (calm || y < -innerHeight || y > b.h) return
  const p = clamp((y - innerHeight * .25) / (b.h - innerHeight * 1.6)); sweepNow = mix(sweepNow, p, 1 - Math.exp(-dt * 8)); const w = innerWidth, h = innerHeight, bw = big.clientWidth || h * .756, x = mix(-bw * .75, w + bw * .5, sweepNow), rock = Math.sin(sweepNow * 26) * 9
  big.style.transform = `translate(${x - bw / 2}px,${-h * .06}px) rotate(${rock}deg)`
  for (const s of spots) { const hitX = x + bw * .24, push = Math.max(0, hitX - s.x), t = push / w; s.el.style.transform = `translate(${s.x + push * 1.06}px,${s.y + Math.sin(Math.min(t * 9, 3)) * -h * .05 + t * t * h * .35}px) rotate(${s.r + t * 60}deg)` }
  end.style.opacity = smooth(.62, .92, sweepNow); $('h2', nots).style.opacity = 1 - smooth(.55, .7, sweepNow) }

$('.logo').onclick = e => { const l = e.currentTarget; l.classList.remove('go'); l.offsetWidth; l.classList.add('go') }
onSeen($('.logo'), '-20% 0px', s => { if (s) $('.logo').classList.add('go'); else $('.logo').classList.remove('go') })

// ───────── 毎フレーム
let prev = performance.now()
function tick(t) { const dt = Math.min(.05, (t - prev) / 1000); prev = t; if (dirtDirty) { compose(); dirtDirty = false } paintSky(dt); drawBits(dt); tickDays(dt); tickTurn(dt); drawWave(); tickNots(dt); requestAnimationFrame(tick) }
const relayout = () => { measure(); layoutWords() }
relayout(); new ResizeObserver(relayout).observe(document.body); addEventListener('resize', relayout); requestAnimationFrame(tick)
