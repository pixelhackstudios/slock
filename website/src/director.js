// Which chapter of the page is on, what Slock does in it, and where the camera looks: each chapter (a [data-shot]
// section) holds its shot while it fills the screen, and flies to the next one's as you scroll on.
import * as THREE from 'three'

const smooth = (t) => t * t * (3 - 2 * t)
const lerp = THREE.MathUtils.lerp
const SETTLE = 0.9 // seconds to make up for a jump, when what the camera follows changes
const NUMBERS = { yaw: 28, pitch: 50, distance: 19, fov: 40, shift: 0, lift: 0, blur: 0, dim: 0, calm: 0 }

/** The shots. `p`: how far through its chapter the page is, 0..1. On a wide screen the words sit to one side and the
 *  picture slides over (`shift`); on a tall one they sit at the bottom and it rises (`lift`). `blur` and `dim`: how soft and dark
 *  what's far off is; `calm`: how much of the shake and smear to leave out. */
const COURSE = new THREE.Vector3(0, 2.5, -72)
const beside = (tall, side, up = 0.16) => (tall ? { lift: -up } : { shift: side * 0.17 })
const SHOTS = {
  tilt: (w, p, tall) => ({ target: w.followPivot, distance: tall ? 21 : 19, ...beside(tall, 1) }),
  speed: (w, p, tall) => ({ target: w.runPivot, yaw: 16, pitch: 47, distance: tall ? 13 : 11, fov: 54, ...beside(tall, 1) }),
  swurms: (w, p, tall) => ({ target: w.huntPivot, yaw: 30, pitch: 52, distance: tall ? 19 : 17, ...beside(tall, -1.15) }),
  walls: (w, p, tall) => ({ target: w.smash.at.clone().add(new THREE.Vector3(-0.6, 0.4, 0)), yaw: lerp(-46, 38, smooth(p)), pitch: lerp(24, 36, p),
    distance: (tall ? 12.5 : 9) + 1.5 * p, fov: 46, ...beside(tall, 1) }),
  watch: (w, p, tall) => ({ target: COURSE, yaw: tall ? 6 : 24, pitch: 30, distance: tall ? 120 : 84, calm: 1 }),
  pad: (w, p, tall) => ({ target: w.followPivot, distance: tall ? 24 : 20, blur: 1, dim: 0.62, calm: 1 }),
  shelf: (w, p, tall) => ({ target: w.followPivot, yaw: 40, pitch: 58, distance: tall ? 27 : 25, blur: 1, dim: 0.8, calm: 1 }),
  finish: (w, p, tall) => (tall ? { target: COURSE, yaw: 6, pitch: 40, distance: 118, lift: -0.1, calm: 1 }
    : { target: COURSE, yaw: 30 - p * 10, pitch: 34, distance: 74, calm: 1 }),
}
SHOTS.dive = SHOTS.tilt
const ACTS = { speed: 'run', swurms: 'hunt', walls: 'smash', watch: 'run', finish: 'run' } // (and 'play' in the rest)

export class Director {
  /** `snap`: cut from shot to shot instead of flying between them (when motion is turned down). */
  constructor(world, chapters, { snap = false } = {}) {
    this.world = world
    this.snap = snap
    this.chapters = chapters.map((el) => ({ el, name: el.dataset.shot }))
    this.active = null
    this.last = null
    this.off = null     // what's left of the last jump
    this.jumped = false
    world.events.addEventListener('again', () => { this.jumped = true })
    this.measure()
  }

  /** Where each chapter is on the page (on load and resize). */
  measure() {
    const vh = window.innerHeight
    this.tall = window.innerWidth / vh < 0.8
    for (const c of this.chapters) {
      const top = c.el.getBoundingClientRect().top + window.scrollY
      // Held from a little before the chapter fills the screen until the next one shows.
      c.from = top - 0.2 * vh
      c.to = top + Math.max(0, c.el.offsetHeight - vh)
    }
    this.diveEnds = this.chapters[0].el.offsetHeight
  }

  /** How far through the dive scroll position `y` is, 0..1. */
  dive(y) {
    const t = THREE.MathUtils.clamp(y / this.diveEnds, 0, 1)
    return this.snap ? Math.round(t) : t
  }

  /** The camera's view at scroll position `y`, having set Slock to that chapter's act. */
  view(y, dt) {
    const at = this._where(y)
    this.active = { name: at.on.name, el: at.on.el, p: at.on === at.c ? at.p : 0 }
    const act = ACTS[this.active.name] ?? 'play'
    if (act !== this.world.act) {
      this.world.setAct(act)
      this.jumped = true
    }
    const view = this._blend(at)
    if (this.jumped && this.last && !this.snap) {
      const off = { target: this.last.target.clone().sub(view.target), age: 0 }
      for (const k in NUMBERS) off[k] = this.last[k] - view[k]
      off.over = SETTLE * THREE.MathUtils.clamp(off.target.length() / 60, 0.6, 1.4)
      this.off = off
    }
    this.jumped = false
    if (this.off) {
      const left = 1 - smooth(Math.min(1, (this.off.age += dt) / this.off.over))
      view.target.addScaledVector(this.off.target, left)
      for (const k in NUMBERS) view[k] += this.off[k] * left
      if (!left) this.off = null
    }
    return (this.last = view)
  }

  _where(y) {
    const cs = this.chapters
    let i = 0
    while (i < cs.length - 1 && y >= cs[i + 1].from) i++
    const [c, next] = [cs[i], cs[i + 1]]
    const p = c.to > c.from ? THREE.MathUtils.clamp((y - c.from) / (c.to - c.from), 0, 1) : 0.5
    let t = next && y > c.to ? smooth(THREE.MathUtils.clamp((y - c.to) / (next.from - c.to), 0, 1)) : 0
    if (this.snap) t = Math.round(t)
    return { c, next, p, t, on: t > 0.5 ? next : c }
  }

  _blend({ c, next, p, t }) {
    const shot = (name, p) => ({ ...NUMBERS, ...SHOTS[name](this.world, p, this.tall) })
    const a = shot(c.name, p)
    a.target = a.target.clone()
    if (!t) return a
    const b = shot(next.name, 0)
    a.target.lerp(b.target, t)
    for (const k in NUMBERS) a[k] = lerp(a[k], b[k], t)
    return a
  }
}
