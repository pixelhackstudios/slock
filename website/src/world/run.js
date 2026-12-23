// The run: Slock flat out from wherever it is, through every gate and up every ramp to the top of the course, then round
// again. It's on rails: a route through each maze that likes its straights long, taken as fast as its corners allow.
import * as THREE from 'three'
import { FLOOR, LEVEL } from './section.js'

const TOP = 21, CORNER = 11.5, ACCEL = 60, BRAKE = 130 // tiles a second (and a second again)
const HOP = 1.5                  // how high it flies off the top of a ramp, over the straight line to where it lands
const STEP = 0.06                // between the points of the route
const TURN = 3                   // a corner costs as much as this many tiles
const DIRS = [[0, 1], [1, 0], [-1, 0], [0, -1]]

export class Run {
  /** `sections`: the course, which may still be growing. The callbacks say what just happened, and where. */
  constructor(sections, { eat, gate, land, again }) {
    this.sections = sections
    this.say = { eat, gate, land, again }
    this.at = new THREE.Vector3()   // on the floor, under Slock's middle
    this.vel = new THREE.Vector3()
    this.size = 1
    this.air = 0                    // how far through a hop it is, 0..1
    this.route = []
    this.i = 0
  }

  /** Set off from `tile` of the first section. */
  start(tile) {
    this.route = []
    this.i = 0
    this.speed = 0
    this.leg = -1
    this.open = -1                  // the last section whose gate is open
    this._extend(tile)
    this._place()
  }

  update(dt) {
    const { route } = this
    if (!route.length) return
    let left = dt
    while (left > 1e-6) {
      if (this.i >= route.length - 1 && !this._extend()) {
        this.say.again()
        this.start(this.sections[0].tileUnder(new THREE.Vector3(...this.sections[0].start)))
        return
      }
      const p = route[Math.floor(this.i)]
      const size = this.sections[p.section].tile
      this.speed = Math.min(p.most, this.speed + ACCEL * size * left)
      const go = Math.min(left, (Math.floor(this.i) + 1 - this.i) * STEP / Math.max(this.speed, 0.5))
      this.i += go * Math.max(this.speed, 0.5) / STEP
      if (Math.abs(this.i - Math.round(this.i)) < 1e-6) this.i = Math.round(this.i)
      left -= go
      this._passed(p, route[Math.min(route.length - 1, Math.floor(this.i))])
    }
    this._place()
  }

  _passed(a, b) {
    if (a === b) return
    // The gate opens just as it gets there.
    const soon = this.route[Math.min(this.route.length - 1, Math.floor(this.i) + 75)]
    if (soon.section > this.open && !soon.air && soon.tile[1] === this.sections[soon.section].length - 1) {
      this.open = soon.section
      this.say.gate(this.sections[soon.section])
    }
    if (a.air && !b.air) this.say.land(b.at)
    if (b.air || (a.tile === b.tile && a.section === b.section)) return
    this.say.eat(this.sections[b.section], ...b.tile)
  }

  _place() {
    const k = Math.min(this.i, this.route.length - 1.001)
    const [a, b] = [this.route[Math.floor(k)], this.route[Math.floor(k) + 1]]
    if (!b) return
    this.at.lerpVectors(a.at, b.at, k % 1)
    this.vel.subVectors(b.at, a.at).normalize().multiplyScalar(this.speed)
    this.size = this.sections[a.section].tile
    this.air = a.air || 0
  }

  // The way through the next section, if it's here yet: up its ramp, off the top, and through its maze to its gate.
  _extend(from = null) {
    const s = this.sections[this.leg + 1]
    if (!s) return false
    const n = ++this.leg
    const out = []
    const put = (at, tile, air = 0) => out.push({ at, tile, section: n, air })
    if (!from) {
      const last = this.route.at(-1).at
      const top = [s.centre, s.mazeStart - 1]
      const lip = s.tileCentre(...top)
      lip.z -= s.tile / 2
      lip.y = s.floors[top[0]][top[1]][2]
      line(last, s.tileCentre(s.centre, 1), (p) => put(p, [s.centre, 1]))
      line(s.tileCentre(s.centre, 1), lip, (p) => put(p, top))
      from = s.landing
      const down = s.tileCentre(...from)
      const flight = Math.ceil(lip.distanceTo(down) * 1.12 / STEP)
      for (let i = 1; i < flight; i++) {
        const t = i / flight
        const p = lip.clone().lerp(down, t)
        p.y += 4 * HOP * s.tile * t * (1 - t)
        put(p, from, t)
      }
    }
    const tiles = this._way(s, from)
    // Corners are cut round, half a tile each way.
    let at = s.tileCentre(...tiles[0])
    put(at.clone(), tiles[0])
    tiles.forEach((t, i) => {
      if (!i) return
      const here = s.tileCentre(...t)
      const next = tiles[i + 1]
      const before = tiles[i - 1]
      const turns = next && (next[0] - t[0] !== t[0] - before[0] || next[1] - t[1] !== t[1] - before[1])
      if (!turns) {
        line(at, here, (p) => put(p, t))
        at = here
        return
      }
      const into = here.clone().lerp(s.tileCentre(...before), 0.5)
      const off = here.clone().lerp(s.tileCentre(...next), 0.5)
      line(at, into, (p) => put(p, t))
      const bend = new THREE.QuadraticBezierCurve3(into, here, off)
      const steps = Math.ceil(bend.getLength() / STEP)
      for (let k = 1; k <= steps; k++) {
        put(bend.getPoint(k / steps), t)
        out.at(-1).bend = true
      }
      at = off
    })
    // As fast as it can go at each point, slowing down in time for each corner.
    let most = TOP * s.tile
    for (let i = out.length - 1; i >= 0; i--) {
      most = Math.min((out[i].bend ? CORNER : TOP) * s.tile, Math.sqrt(most * most + 2 * BRAKE * s.tile * STEP))
      out[i].most = most
    }
    this.route.push(...out)
    return true
  }

  // The cheapest way from a tile to the gate, counting corners as extra distance.
  _way(s, from) {
    const open = (c, r) => s.tileAt(c, r) === FLOOR && [LEVEL.MAIN, LEVEL.CLIMB].includes(s.levelAt(c, r))
    const goal = [s.centre, s.length - 1]
    const best = new Map()
    const queue = [{ t: from, d: 0, cost: 0, back: null }]
    while (queue.length) {
      let least = 0
      queue.forEach((q, i) => { if (q.cost < queue[least].cost) least = i })
      const [here] = queue.splice(least, 1)
      const k = `${here.t},${here.d}`
      if (best.has(k)) continue
      best.set(k, here)
      if (here.t[0] === goal[0] && here.t[1] === goal[1]) {
        const way = []
        for (let n = here; n; n = n.back) way.unshift(n.t)
        return way
      }
      DIRS.forEach(([c, r], d) => {
        const t = [here.t[0] + c, here.t[1] + r]
        if (open(...t) && !best.has(`${t},${d}`)) queue.push({ t, d, cost: here.cost + 1 + (here.back && d !== here.d ? TURN : 0), back: here })
      })
    }
    return [from]
  }

  /** Put back what it ate and shut the gates behind it. */
  tidy() {
    for (const s of this.sections) {
      s.refill()
      if (s.barrier) s.barrier.visible = true
    }
  }
}

function line(a, b, put) {
  const n = Math.max(1, Math.round(a.distanceTo(b) / STEP))
  for (let i = 1; i <= n; i++) put(a.clone().lerp(b, i / n))
}
