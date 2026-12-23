import '@fontsource-variable/archivo'
import './styles.css'
import Lenis from 'lenis'
import * as THREE from 'three'
import { Director } from './director.js'
import { setupDownloads } from './downloads.js'
import { setupFilm } from './film.js'
import { setupPlayer } from './player.js'
import { Quality } from './quality.js'
import { World } from './world/world.js'

const root = document.documentElement
const $ = (query) => document.querySelector(query)
const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches
const touch = matchMedia('(pointer: coarse)').matches
const wait = (ms) => new Promise((done) => { setTimeout(done, ms) })
const clamp = THREE.MathUtils.clamp
setupDownloads()
setupPlayer()
const film = setupFilm($('.chapter--film'), reduced)

// ------------------------------------------------------------------ scrolling

history.scrollRestoration = 'manual'
const lenis = reduced ? null : new Lenis({ lerp: 0.1 })
const scrolled = () => (lenis ? lenis.scroll : scrollY)
const gently = (t) => (t < 0.5 ? 2 * t * t : 1 - (2 - 2 * t) ** 2 / 2)
for (const a of document.querySelectorAll('[data-scroll]')) {
  a.addEventListener('click', (e) => {
    const target = document.getElementById(a.getAttribute('href').slice(1))
    if (!target) return
    e.preventDefault()
    // Chapters start at the top of the screen, or where they're at their best; the soundtrack sits in the middle.
    const { top, height } = target.getBoundingClientRect()
    const into = { watch: height - innerHeight, play: innerHeight * 0.1, soundtrack: -Math.max(90, (innerHeight - height) / 2) }[target.id] ?? 0
    const to = target.id === 'top' ? 0 : top + scrollY + into
    if (lenis) lenis.scrollTo(to, { duration: clamp(Math.abs(to - scrollY) / innerHeight * 0.45, 1.5, 3), easing: gently })
    else scrollTo(0, to)
  })
}

// ------------------------------------------------------------------ the world

let world = null
try {
  world = new World($('#world'), { shadowSize: touch ? 1024 : 2048 })
} catch {
  noWorld()
}
if (world) await start().catch((err) => {
  console.error(err)
  noWorld()
})

// Without WebGL the words stand on their own, over a still from the game.
function noWorld() {
  root.classList.add('no-webgl', 'ready', 'words')
}

async function start() {
  const canvas = $('#world')
  const loader = $('.loader-row')
  const cards = [...document.querySelectorAll('.shelf li')]
  const quality = new Quality(world, Math.min(devicePixelRatio, touch ? 1.5 : 2), touch ? 1 : 0)
  await Promise.all([world.load((p) => loader.style.setProperty('--p', p.toFixed(3)), cards.map((li) => li.dataset.pickup)),
    document.fonts.load('1em Slock')])
  world.autopilotOn = !reduced
  if (reduced) world.stage.stand()

  const chapters = [...document.querySelectorAll('[data-shot]')]
  const director = new Director(world, chapters, { snap: reduced })
  const resize = () => {
    world.resize(canvas.clientWidth, canvas.clientHeight)
    director.measure()
  }
  resize()
  addEventListener('resize', resize)
  document.fonts.ready.then(() => director.measure())
  addEventListener('pointermove', (e) => {
    if (e.pointerType === 'mouse' && !reduced) world.stage.want.set(e.clientX / innerWidth * 2 - 1, 1 - e.clientY / innerHeight * 2)
  })

  // The rest of the course: worth a short wait, but on a slow connection it can turn up later.
  await Promise.race([world.loadCourse(), wait(Math.max(400, 3000 - performance.now()))])
  world.shown = true
  await world.warm()
  // The words too: draw them all once behind the loader (not quite solid, or the browser skips what's under it).
  root.classList.add('warming', 'words')
  for (let i = 0; i < 12; i++) await new Promise(requestAnimationFrame)
  root.classList.remove('warming', 'words')

  const hero = $('.hero')
  const show = setupShow(world, director, cards)
  let last = performance.now()
  const frame = (t, by = null) => {
    if (by === null) requestAnimationFrame(frame)
    lenis?.raf(t)
    const dt = by ?? clamp((t - last) / 1000, 0, 0.1)
    if (by === null) quality.frame(t - last)
    last = t
    const y = scrolled()
    if (film.update(dt)) return // (it covers the world: nothing to draw)
    const dive = (world.dive = director.dive(y))
    const view = director.view(y, dt)
    show.before()
    world.update(dt, view)
    show.after(dt)
    world.render()
    hero.style.setProperty('--hero', Math.max(0, 1 - dive / 0.16).toFixed(3))
    hero.classList.toggle('gone', dive > 0.16)
    root.classList.toggle('diving', dive > 0.12)
    if (world.stage.clock > 1.3) root.classList.add('words')
  }
  if (import.meta.env.DEV) window.slock = { world, director, quality, lenis, frame }
  root.classList.add('ready')
  requestAnimationFrame(frame)
}

// What the page adds to the picture: whose words are on, the numbers that fly off Slock, the controller's labels, and the
// powerups over their cards.
function setupShow(world, director, cards) {
  const swurms = $('#swurms')
  const pops = $('.pops')
  const tally = $('.tally')
  const labels = [...document.querySelectorAll('.pad-labels > div')]
  const lines = labels.map(() => $('.pad-lines').appendChild(document.createElementNS('http://www.w3.org/2000/svg', 'path')))
  const note = $('.pad-note')
  const [plugIn, plugged] = [note.textContent, "That's yours. Push a stick."]
  let on = null
  let points = 0
  let beat = 0

  const pop = (text, look, at) => {
    const el = document.createElement('span')
    const [x, y] = world.onPage(at)
    el.className = look
    el.textContent = text
    el.style.translate = `${clamp(x, 90, innerWidth - 90)}px ${clamp(y, 90, innerHeight - 60)}px`
    el.addEventListener('animationend', () => el.remove())
    pops.append(el)
  }
  const { events } = world
  events.addEventListener('eat', ({ detail }) => {
    if (world.act !== 'run') return
    points += detail.kind === 'gold' ? 30 : 10
    beat = 1
    tally.textContent = `+${points.toLocaleString('en')}`
  })
  events.addEventListener('again', () => { points = 0 })
  events.addEventListener('hit', ({ detail }) => { if (on === 'swurms') pop('-12 seconds', 'slime', detail.at) })
  events.addEventListener('chomp', ({ detail }) => { if (on === 'swurms') pop('+10 seconds', 'blue', detail.at) })

  return {
    /** Before the world moves: what this chapter asks of it. */
    before() {
      const { name, el, p } = director.active
      if (name !== on) {
        for (const c of director.chapters) c.el.classList.toggle('on', c.el === el && name !== 'dive')
        on = name
        points = 0
        tally.textContent = ''
      }
      const powered = name === 'swurms' && p > 0.45
      world.holdPower(powered)
      swurms.classList.toggle('powered', powered)
      world.smashAt = 0.06 + 1.55 * p
    },
    /** After it has: what follows it on the page. */
    after(dt) {
      const { name } = director.active
      beat *= Math.exp(-dt / 0.12)
      if (name === 'speed' && points) {
        const [x, y] = world.onPage(world.mover.pos.clone().add(new THREE.Vector3(0, 1.1, 0)))
        const hot = Math.min(1, points / 1500)
        tally.style.transform = `translate(${x.toFixed(1)}px, ${y.toFixed(1)}px) translate(24px, -100%) scale(${(0.8 + 0.5 * hot + 0.16 * beat).toFixed(3)})`
        tally.style.setProperty('--hot', `${Math.round(hot * 100)}%`)
      }
      tally.classList.toggle('on', name === 'speed' && points > 0)

      const tall = innerWidth / innerHeight < 0.8
      const { pad } = world
      if (pad) {
        const real = [...(navigator.getGamepads?.() ?? [])].find((g) => g?.connected && g.axes.length >= 2) ?? null
        const wide = 2 * 10.5 * Math.tan(Math.PI / 9) * innerWidth / innerHeight // of the view, that far off
        pad.update(dt, world.now, world.camera, { hand: world.hand, real, up: name === 'pad' ? 1 : 0, at: [0, tall ? 0.35 : -0.75],
          size: tall ? Math.min(2.4, wide * 0.45) : Math.min(2.9, wide * 0.2), lamps: world.stage.lamps.children })
        if (name === 'pad') {
          note.textContent = real ? plugged : plugIn
          labels.forEach((label, i) => {
            label.classList.toggle('using', !!pad.using[label.dataset.use])
            const r = label.getBoundingClientRect()
            const left = label.classList.contains('is-left')
            const [x, y] = pad.on(label.dataset.part, world.camera, innerWidth, $('#world').clientHeight)
            const [ax, ay] = [left ? r.right + 14 : r.left - 14, r.top + r.height * 0.3]
            const bend = x + (ax - x) * 0.55
            lines[i].setAttribute('d', `M${ax.toFixed(1)} ${ay.toFixed(1)}H${bend.toFixed(1)}L${x.toFixed(1)} ${y.toFixed(1)}`)
          })
        }
      }

      const [first, final] = [cards[0].getBoundingClientRect(), cards.at(-1).getBoundingClientRect()]
      world.shelf.visible = first.top < innerHeight * 1.2 && final.bottom > -innerHeight * 0.2
      if (world.shelf.visible) {
        world.shelf.place(world.camera, cards.map((li) => {
          const r = li.getBoundingClientRect()
          return { left: r.left, top: r.top, width: r.width, height: r.width }
        }), $('#world').clientHeight)
      }
    },
  }
}
