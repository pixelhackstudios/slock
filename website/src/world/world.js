// The game's world on the page: the renderer, the course, Slock and what it's up to, and the camera. The page picks the
// act (setAct) and the shot (see director.js); this plays it.
import * as THREE from 'three'
import { Assets } from './assets.js'
import { Autopilot } from './autopilot.js'
import { JELLY, Jelly } from './jelly.js'
import { AMBER, PIPES, POWERED, aimShadow, light } from './look.js'
import { Pad } from './pad.js'
import { TiltRig } from './rig.js'
import { Run } from './run.js'
import { SectionView } from './section.js'
import { Shelf } from './shelf.js'
import { Smash } from './smash.js'
import { city } from './city.js'
import { Post } from './post.js'
import { Sparks, Trail } from './sparks.js'
import { Stage } from './stage.js'
import { HEIGHT_RATIO, SlockBody } from './slock.js'

const JITTER_FILTER = 0.025       // tilt_rig.gd: smooths frame-to-frame jitter only
const BANK = 0.17                 // ... and how long the view takes to lean into a corner on the run
const PEN = new THREE.Vector3(4.5, 0, -15.5)
const FOLLOW_SMOOTHING = 0.18
const POWER_DURATION = 10
const POWER_FLASH = 2
const HIT_REACH = 0.9
const HIT_COOLDOWN = 1
const SWURM_RESPAWN = 5
const HUNT_FROM = [19, 14]        // where Slock starts after the swurms: just outside their pen
const RISE = 26                   // a section that arrives late comes up from this far below
const EMBER = [2.4, 0.75, 0.12], RED = [2.2, 0.06, 0.06], BLUE = [0.22, 0.45, 2.6], SLIME = [0.25, 1.9, 0.15], GOLD = [2.4, 1.1, 0.1],
  TEAL = [0.2, 2.2, 2]
const UP = new THREE.Vector3(0, 1, 0)
const smooth = THREE.MathUtils.smoothstep
const WIDEST = 1.9                // the shots are framed for screens up to this wide; wider ones show more void

export class World {
  constructor(canvas, { shadowSize = 2048 } = {}) {
    this.renderer = new THREE.WebGLRenderer({ canvas, antialias: false, powerPreference: 'high-performance' })
    this.post = new Post(this.renderer)
    this.renderer.shadowMap.enabled = true
    this.renderer.shadowMap.type = THREE.PCFShadowMap
    this.renderer.outputColorSpace = THREE.SRGBColorSpace
    this.scene = new THREE.Scene()
    this.camera = new THREE.PerspectiveCamera(40, 1, 0.08, 250)
    this.rig = new TiltRig(this.camera)
    this.size = new THREE.Vector2(1, 1)
    // Per-frame values the shaders share: the clock, the drawing size, and outline widths in pixels (the game's,
    // at its 1600 x 900, a touch heavier where the browser draws them thinner).
    this.frame = {
      time: { value: 0 },
      viewport: { value: new THREE.Vector2(1, 1) },
      inverseProjection: { value: new THREE.Matrix4() },
      outlinePx: { value: 1 },
      orbOutlinePx: { value: 1.25 },
      modelOutlinePx: { value: 1 },
      behind: { value: this.post.behind.texture },
    }
    this.sun = light(this.scene, this.renderer)
    this.sun.shadow.mapSize.set(shadowSize, shadowSize)
    this.now = 0
    this.hand = new THREE.Vector2()    // the autopilot's hand on the board this frame, -1..1
    this.autopilotOn = true
    this.act = 'play'
    this.smashAt = 0                   // how far into the smash it is, in seconds: the scroll decides
    this.events = new EventTarget()    // 'eat', 'power', 'fall', 'hit', 'chomp', 'gate', 'again'
    this._powerUntil = 0
    this._hitUntil = new Map()
    this._shift = [0, 0]
  }

  /** The first section, Slock and the powerups' shelf. */
  async load(progress, shelf = []) {
    const assets = (this.assets = await new Assets(this.renderer).load(progress))
    const first = (this.home = new SectionView(assets.first, assets, this.frame))
    this.sections = [first]
    this.scene.add(first)
    this.shelf = new Shelf(shelf, assets, this.frame)
    this.scene.add(this.shelf)
    this.slock = new Jelly(assets.jelly, JELLY.slock, this.frame, true)
    this.scene.add(this.slock)
    this.scene.add(city(this.frame.time))
    this.sparks = new Sparks()
    this.trail = new Trail()
    this.stage = new Stage(assets, this.frame, this.sparks)
    this.scene.add(this.sparks, this.trail, this.stage, this.stage.lamps)
    this.slockLight = new THREE.PointLight(0xff1a10, 5, 6, 1.2)
    this.scene.add(this.slockLight)
    this.dive = 0          // how far through the dive the page is, 0..1 ...
    this.landed = false    // ... and whether Slock is down in the maze, playing
    this._speed = this._kick = this._shake = this._streaks = 0
    this._was = new THREE.Vector3()
    this._flown = new THREE.Vector3()  // which way the camera's going, and how fast
    this._flight = this._blue = 0
    this.body = new SlockBody(first, this.slock, () => this.rig.gravityDir())
    this.body.onFall = () => this._emit('fall')
    this.autopilot = new Autopilot(first, this.body, this.rig)
    this.followPivot = this._followGoal()
    this._followVel = new THREE.Vector3()
    this.huntPivot = this.followPivot.clone()
    this.runPivot = this.followPivot.clone()
    this.run = new Run(this.sections, {
      eat: (s, col, row) => {
        const item = s.items.find((i) => !i.eaten && i.tile[0] === col && i.tile[1] === row)
        if (item && ['pellet', 'gold', 'power'].includes(item.kind)) this._take(s, item, this.run.vel)
      },
      gate: (s) => {
        if (s.barrier) s.barrier.visible = false
        const at = new THREE.Vector3(...s.exit)
        for (let i = 0; i < 70; i++) { // a pillar of light
          const round = new THREE.Vector3(1, 0, 0).applyAxisAngle(UP, Math.random() * Math.PI * 2).multiplyScalar(0.1 + Math.random() * 0.45)
          this.sparks.spark(at.clone().add(round), round.multiplyScalar(3).setY(8 + Math.random() * 18), TEAL, 0.5 + Math.random() * 0.7,
            0.04 + Math.random() * 0.05, 9, 0.05)
        }
        this.sparks.ring(at.clone().setY(at.y + 1.2), TEAL, 9, 0.9)
        this.sparks.flash(at.clone().setY(at.y + 2), [0.3, 1, 0.95], 7, 12, 0.8)
        this._emit('gate', { at })
      },
      land: (at) => {
        this.slock.hit(UP, 15)
        this._shake = 0.5
        this._kick = 6
        this.sparks.ring(at.clone().add(new THREE.Vector3(0, 0.05, 0)), RED, 3.6, 0.45)
        this.sparks.burst(at, EMBER, 40, 10, 1.1)
      },
      again: () => {
        this.run.tidy()
        this._emit('again')
      },
    })
    this.smash = new Smash(first, assets.loose, assets)
    this.scene.add(this.smash)
    for (const swurm of first.swurms) swurm.releaseAt = 0
    return this
  }

  /** The rest of the course, climbing away from the first section (once). */
  loadCourse() {
    this._course ??= (async () => {
      const later = this.assets.later()
      for (let i = 1; i < this.assets.sectionCount; i++) {
        const section = new SectionView(await this.assets.section(i), this.assets, this.frame, { far: true })
        if (this.shown) { // the page is already up: get it ready out of sight, then it rises into place
          section.position.y = -RISE
          await this._ready(section)
        }
        this.scene.add(section)
        this.sections.push(section)
      }
      await later
      const pad = new Pad(this.assets.models.controller, this.assets, this.frame)
      if (this.shown) await this._ready(pad)
      this.scene.add(pad)
      this.pad = pad
    })()
    return this._course
  }

  // Compile what `thing` is made of, lit as it will be, without stopping the show.
  async _ready(thing) {
    this.renderer.setRenderTarget(this.post.target)
    const compiled = this.renderer.compileAsync(thing, this.camera, this.scene)
    this.renderer.setRenderTarget(null)
    await compiled
  }

  /** Draw everything once, out of sight, so nothing has to be made ready in the middle of the show. */
  async warm() {
    const hidden = [], culled = []
    this.scene.traverse((o) => {
      if (!o.visible) hidden.push(o)
      if (o.frustumCulled) culled.push(o)
    })
    for (const o of hidden) o.visible = true
    for (const o of culled) o.frustumCulled = false
    this.camera.layers.enable(1)
    this.renderer.setRenderTarget(this.post.target)
    await this.renderer.compileAsync(this.scene, this.camera)
    this.post.lens.lens.value.z = 1
    this.render()
    for (const o of hidden) o.visible = false
    for (const o of culled) o.frustumCulled = true
  }

  /** What Slock does while a chapter's on screen: 'play' (the autopilot, after pellets), 'run' (flat out through the
   *  whole course), 'hunt' (after the swurms) or 'smash' (as Slock of Steel, through five walls). */
  setAct(name) {
    if (name === this.act) return
    if (this.act === 'run') this.run.tidy()
    if (this.act === 'smash') this.smash.away()
    if (this.act === 'hunt' || name === 'hunt') this._powerUntil = 0
    this.act = name
    this.autopilot.hunting = name === 'hunt'
    this.autopilot._path = null
    this.slock.rotation.x = 0
    if (name === 'run') {
      this.run.start(this.body.falling ? this.home.landing : this.body.tile)
      this.runPivot.copy(this._runGoal())
    } else if (name === 'hunt') {
      this.body.putOn(HUNT_FROM)
      this.callSwurmsHome(0.35)
    }
    this._was.set(0, 0, 0)
    this.trail.points.length = 0
  }

  // Slock, whatever it's up to: where its middle is, how fast it's going, how big it is, and whether it's off the floor.
  get mover() {
    const { body, run, smash } = this
    if (this.act === 'run') {
      const height = run.size * HEIGHT_RATIO
      return { pos: run.at.clone().add(new THREE.Vector3(0, height / 2 + 0.02, 0)), vel: run.vel, size: run.size, height, loose: run.air > 0 }
    }
    if (this.act === 'smash') {
      return { pos: smash.at.clone().add(new THREE.Vector3(0, 0.55, 0)), vel: new THREE.Vector3(), size: 1, height: 1.1, loose: true }
    }
    return { pos: body.pos, vel: body.vel, size: body.size, height: body.height, loose: body.falling || !!body.launch }
  }

  /** Where a place in the world is on the page, in pixels. */
  onPage(at) {
    const p = at.clone().project(this.camera)
    return [(p.x + 1) / 2 * this.size.x, (1 - p.y) / 2 * this.size.y]
  }

  /** Back to the pen, and out again one at a time, as at the start of a section. */
  callSwurmsHome(gap = 1.2) {
    this.home.swurms.forEach((swurm, i) => {
      swurm.eatenUntil = 0
      swurm.visible = true
      swurm.reset()
      swurm.releaseAt = this.now + 0.4 + i * gap
    })
  }

  /** Power on (the swurms turn blue) for as long as it's held on, or off. */
  holdPower(on) {
    if (on) this._powerUntil = Math.max(this._powerUntil, this.now + POWER_FLASH + 0.5)
    else if (this._powerHeld) this._powerUntil = 0
    this._powerHeld = on
  }

  /** How much work to put into the picture (see quality.js). */
  setQuality({ dpr, samples, behind, shadows }) {
    this.renderer.setPixelRatio(dpr)
    this.post.setQuality(samples, behind, shadows)
    if (this.size.x > 1) this.resize(this.size.x, this.size.y)
  }

  _emit(type, detail = {}) {
    this.events.dispatchEvent(new CustomEvent(type, { detail }))
  }

  resize(width, height) {
    this.size.set(width, height)
    const dpr = this.renderer.getPixelRatio()
    this.renderer.setSize(width, height, false)
    this.post.resize(Math.round(width * dpr), Math.round(height * dpr))
    this.camera.aspect = width / height
    this._project()
    this.frame.viewport.value.set(width * dpr, height * dpr)
    this.frame.outlinePx.value = 1 * dpr
    this.frame.orbOutlinePx.value = 1.25 * dpr
    this.frame.modelOutlinePx.value = 1 * dpr
  }

  // The projection, with the picture slid over by `_shift` (fractions of the width and height: right and down) to make
  // room for words. On an ultrawide screen it's a fraction of the band the words keep to (see styles.css).
  _project() {
    const { x: w, y: h } = this.size
    const [sx, sy] = this._shift
    if (sx || sy) this.camera.setViewOffset(w, h, -sx * Math.min(w, h * WIDEST), -sy * h, w, h)
    else this.camera.clearViewOffset()
    this.camera.updateProjectionMatrix()
    this.frame.inverseProjection.value.copy(this.camera.projectionMatrixInverse)
  }

  _followGoal() {
    return this.body.pos.clone().add(new THREE.Vector3(0, 0, -this.rig.lookAhead))
  }

  // tilt_rig.gd's critically damped follow.
  _follow(dt) {
    const goal = this._followGoal()
    const omega = 2 / FOLLOW_SMOOTHING
    const x = omega * dt
    const e = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
    const change = this.followPivot.clone().sub(goal)
    const temp = this._followVel.clone().addScaledVector(change, omega).multiplyScalar(dt)
    this._followVel.addScaledVector(temp, -omega).multiplyScalar(e)
    this.followPivot.copy(goal).add(change.add(temp).multiplyScalar(e))
  }

  /** One frame. `view`: where the camera looks from ({ target, yaw, pitch, distance, shift, lift, play }); `play`
   *  lets the board tilt (the player's or the autopilot's hand), otherwise it eases back to level. */
  update(dt, view) {
    dt = Math.min(dt, 0.1)
    const now = (this.now += dt)
    this.frame.time.value = now

    // The hand on the board: the autopilot's (the page plays itself; visitors just watch).
    let want = new THREE.Vector2()
    this.hand = new THREE.Vector2()
    const plays = this.act === 'play' || this.act === 'hunt'
    if (this.act === 'run' && this.landed) {
      if (this.autopilotOn) this.run.update(dt)
      const { vel } = this.run
      if (vel.lengthSq() > 1) {
        this.hand.copy(this.autopilot._toStick([vel.x, -vel.z]))
        want = this.hand.clone().multiplyScalar(Math.min(0.5, 6 / view.distance)) // (from far off, the course stands still)
      }
    } else if (plays && this.autopilotOn && this.landed) {
      const hand = this.autopilot.stick(now)
      if (hand) {
        this.hand.copy(hand)
        const mag = hand.length()
        want = mag > 0 ? hand.clone().normalize().multiplyScalar(Math.pow(Math.min(1, mag), 2.2)) : want
      }
    }
    this.rig.tilt.lerp(want, 1 - Math.exp(-dt / (plays ? JITTER_FILTER : BANK)))

    if (plays || !this.landed) this.body.update(dt)
    const mover = this.mover
    if (this.act === 'run') {
      this.slock.position.copy(mover.pos)
      this.slock.scale.set(mover.size, mover.height, mover.size)
      this.slock.rotation.x = -this.run.air * Math.PI * 2
      this.runPivot.lerp(this._runGoal(), 1 - Math.exp(-dt / 0.1))
    }
    this.slock.step(dt, mover.vel)
    this.slock.visible = this.landed && this.act !== 'smash'
    if (this.act === 'smash') this.smash.show(this.smashAt)
    if (plays) this._eat()
    this._swurms()
    this._pipes(dt)
    for (const s of this.sections) {
      s.update(dt, now)
      if (s.position.y < 0) s.position.y = Math.min(0, s.position.y * Math.exp(-dt / 0.22) + 0.02)
    }
    if (this.shelf.visible) this.shelf.update(now)
    this._follow(dt)
    this.huntPivot.lerp(PEN.clone().lerp(this.body.pos, 0.75), 1 - Math.exp(-dt / 0.3))
    this._rush(dt, mover)

    const pivot = view.target ?? this.followPivot
    const flown = pivot.clone().sub(this.rig.pivot).divideScalar(Math.max(dt, 1e-3))
    this._flown.lerp(flown, 1 - Math.exp(-dt / 0.06))
    this._flight = this._flown.length() * 19 / Math.max(19, view.distance)
    this.rig.pivot.copy(pivot)
    this.rig.yaw = view.yaw
    this.rig.pitch = view.pitch
    this.rig.distance = view.distance
    this.rig.place()
    // The game's camera is where the dive ends; until then the stage has it.
    const home = { at: this.camera.position.clone(), rot: this.camera.quaternion.clone(), fov: 40, slock: this.body.pos }
    const going = Math.abs(this.dive - (this._dive ?? this.dive)) / Math.max(dt, 1e-3)
    this._dive = this.dive
    this._going = (this._going ?? 0) + (going - (this._going ?? 0)) * (1 - Math.exp(-dt / 0.08))
    const { stage } = this
    if (!this.landed && this.dive > 0.985) this._land()
    else if (this.landed && this.dive < 0.95) this._leave()
    let share = 1
    if (!this.landed || stage.visible) stage.update(dt, this.dive, this._going, this.camera.aspect, home)
    const loud = 1 - (view.calm ?? 0)
    let fov = (view.fov ?? 40) + loud * (8 * this._speed ** 2 + this._kick)
    const jolt = loud * this._shake ** 2 * 0.4
    let [jx, jy] = [jolt * Math.sin(now * 71), jolt * Math.sin(now * 59 + 1.3)]
    const last = this.post.last.uniforms
    if (this.dive < 1) {
      this.post.lens.lens.value.set(...stage.focus, 0)
      this.camera.position.copy(stage.at)
      this.camera.quaternion.copy(stage.rot)
      fov = stage.fov
      share = stage.after
      jx += stage.jolt[0]
      jy += stage.jolt[1]
      last.rush.value = stage.rush
      last.zoom.value = 1
      last.middle.value.set(0.5, 0.5)
    } else {
      // Smeared along the way Slock's going, round Slock; or, when the camera flies from shot to shot, along its way.
      this.post.lens.lens.value.set(11.5, 7, view.blur ?? 0, view.dim ?? 0)
      const flying = smooth(this._flight, 35, 130)
      const from = flying > 0.2 ? this.rig.pivot : mover.pos
      const way = flying > 0.2 ? this._flown : mover.vel
      const p = from.clone().project(this.camera)
      const q = from.clone().add(way.clone().normalize()).project(this.camera).sub(p)
      last.rush.value = Math.min(1, Math.max(loud * (this._speed ** 2 * 0.8 + this._kick * 0.05), flying))
      last.zoom.value = 0
      last.middle.value.set(p.x / 2 + 0.5, p.y / 2 + 0.5)
      if (q.lengthSq() > 1e-8) last.way.value.set(q.x * this.camera.aspect, q.y).normalize()
    }
    this.camera.translateX(jx).translateY(jy)
    this.camera.fov = fov
    stage.visible = this.dive < 0.97
    // The night starts further off when the camera stands back to see the whole course.
    const back = Math.max(0, view.distance - 24)
    this.scene.fog.near = 32 + back * 0.9 * share
    this.scene.fog.far = 85 + back * 1.9 * share
    this._shift = [(view.shift ?? 0) * share, (view.lift ?? 0) * share]
    this._project()
    this.camera.updateMatrixWorld()
    if (this.dive < 0.35) aimShadow(this.sun, stage.foot, 40)
    else aimShadow(this.sun, this.rig.pivot, Math.max(30, view.distance * 2.2))
  }

  _land() {
    this.landed = true
    this.autopilot._path = null
    this.slock.visible = true
    this.stage.jelly.visible = false
    this.stage.red.intensity = 0
    const feet = this.body.pos.clone().add(new THREE.Vector3(0, -this.body.height / 2 + 0.05, 0))
    this.sparks.ring(feet, RED, 3.6, 0.45)
    this.sparks.burst(feet, RED, 45, 10, 1.1)
    this.slock.hit(new THREE.Vector3(0, 1, 0), 14)
    this._shake = 0.55
  }

  _leave() {
    this.landed = false
    this.body.reset()
    this.rig.tilt.set(0, 0)
    this.slock.visible = false
    this.stage.jelly.visible = true
  }

  // What makes it feel as fast as it is (rush.gd): the view opens, Slock burns, streaks go by, walls throw sparks.
  _rush(dt, body) {
    const { sparks } = this
    const v = body.vel
    const target = this.landed ? THREE.MathUtils.clamp((v.length() / body.size - 5) / 13, 0, 1) : 0
    this._speed += (target - this._speed) * (1 - Math.exp(-dt * (target > this._speed ? 9 : 5)))
    this._kick = Math.max(0, this._kick * Math.exp(-4 * dt) - dt)
    this._shake = Math.max(0, this._shake - 2.6 * dt)
    this.slock.shell.material.userData.own.heat.value = this._speed
    this.slockLight.position.copy(body.pos).y += this.act === 'smash' ? 1.8 : 0.9
    this.slockLight.color.setHex(this.act === 'smash' ? 0xffa050 : 0xff1a10)
    this.slockLight.intensity = this.landed ? 5 + 7 * this._speed + (this.act === 'smash' ? 14 * this.smash.blow : 0) : 0
    const feet = body.pos.clone().add(new THREE.Vector3(0, -body.height / 2 + 0.05, 0))
    this.trail.update(this.now, feet, body.size * 0.46, this._speed)
    if (this.landed && !body.loose) {
      const flat = this._was.clone().setY(0)
      const way = flat.clone().normalize()
      const lost = (flat.length() - v.dot(way)) / body.size
      if (lost > 5 && Math.abs(v.clone().cross(way).y) < 1) {
        const hard = Math.min(1, lost / 16)
        const at = body.pos.clone().addScaledVector(way, 0.5 * body.size)
        const side = way.clone().cross(new THREE.Vector3(0, 1, 0))
        for (let i = 0; i < 8 + 50 * hard * hard; i++) {
          const out = side.clone().multiplyScalar((Math.random() * 2 - 1) * 1.6).add(new THREE.Vector3(0, Math.random(), 0))
            .addScaledVector(way, -0.1 - 0.8 * Math.random()).normalize().multiplyScalar(3 + Math.random() * (4 + 13 * hard))
          sparks.spark(at, out, Math.random() < 0.65 ? EMBER : RED, 0.2 + Math.random() * 0.35, 0.018 + Math.random() * 0.027)
        }
        sparks.flash(at.clone().add(new THREE.Vector3(0, 0.5, 0)).addScaledVector(way, -0.3), [1, 0.45, 0.2], 7 * hard, 5, 0.18)
        this._shake = Math.max(this._shake, 0.4 * hard * hard)
      }
      this._streaks += 110 * this._speed * dt
      const run = v.clone().normalize()
      const across = run.clone().cross(new THREE.Vector3(0, 1, 0)).normalize()
      for (; this._streaks >= 1; this._streaks--) {
        if (this._speed < 0.25) continue
        const k = (0.25 + 0.55 * Math.random()) * this._speed
        sparks.spark(body.pos.clone().addScaledVector(run, Math.random() * 12)
          .addScaledVector(across, (1.2 + Math.random() * 7.8) * (Math.random() < 0.5 ? 1 : -1))
          .add(new THREE.Vector3(0, 0.8 + Math.random() * 3.7, 0)), run.clone().multiplyScalar(-v.length() * 0.7), [0.5 * k, 0.75 * k, 1.1 * k], 0.3, 0.018, 0, 0.07)
      }
    }
    this._was.copy(v)
    sparks.update(dt)
  }

  _eat() {
    const b = this.body
    if (b.falling || b.launch) return
    const s = this.home
    const [col, row] = b.tile
    const item = s.items.find((i) => !i.eaten && i.tile[0] === col && i.tile[1] === row)
    if (!item || Math.abs(item.at[1] - b.pos.y) > s.tile * 1.5) return
    if (item.kind === 'power' && this.act === 'hunt') return // (there, the power comes and goes with the words)
    this._take(s, item, b.vel)
  }

  // Slock eats `item`, going at `vel`.
  _take(section, item, vel) {
    const kind = section.eat(...item.tile)
    const at = new THREE.Vector3(...item.at)
    if (kind === 'power') {
      this._powerUntil = this.now + POWER_DURATION
      this.sparks.burst(at, BLUE, 90, 16, 1.3)
      this.sparks.ring(at, BLUE, 9, 0.7)
      this._emit('power', { at })
      return
    }
    const color = kind === 'gold' ? GOLD : [0.2, 0.7, 2.4]
    this.sparks.burst(at, color, 7, 7, 0.9, vel.clone().multiplyScalar(0.06), 0.3)
    this.sparks.ring(at.clone().setY(at.y - 0.26), color.map((c) => c * 0.5), 1.1, 0.28)
    this._emit('eat', { kind, at })
  }

  _runGoal() {
    return this.run.at.clone().addScaledVector(this.run.vel, 0.11)
  }

  // The pipes in the walls: amber, or blue while the power lasts, flickering as it runs out.
  _pipes(dt) {
    const left = this._powerUntil - this.now
    const on = left > 0 ? (left < POWER_FLASH ? 0.5 + 0.5 * Math.sin(this.now * 20) : 1) : 0
    this._blue += (on - this._blue) * (1 - Math.exp(-dt / 0.07))
    PIPES.lerpColors(AMBER, POWERED, this._blue)
  }

  get powered() { return this.now < this._powerUntil }

  _swurms() {
    const s = this.home
    const b = this.body
    const flashing = this._powerUntil - this.now < POWER_FLASH && this.now % 0.3 < 0.15
    const look = this.powered ? (flashing ? JELLY.flash : JELLY.scared) : JELLY.swurm
    for (const swurm of s.swurms) {
      if (swurm.look !== look) {
        swurm.setLook(look)
        swurm.look = look
      }
      swurm.speedScale = this.powered ? 0.55 : 1
      if (swurm.eatenUntil) {
        if (this.now < swurm.eatenUntil) continue
        swurm.eatenUntil = 0
        swurm.visible = true
        swurm.reset()
      }
      if (b.falling || b.launch || (this.act !== 'play' && this.act !== 'hunt') || !this.landed) continue
      const d = b.pos.clone().sub(swurm.head.position)
      const reach = HIT_REACH * s.tile
      if (Math.abs(d.x) >= reach || Math.abs(d.y) >= b.height || Math.abs(d.z) >= reach) continue
      if (this.powered) {
        swurm.visible = false
        swurm.eatenUntil = this.now + SWURM_RESPAWN
        const at = swurm.head.position.clone()
        this.sparks.burst(at, BLUE, 70, 14, 1.3)
        this.sparks.ring(at, BLUE, 5, 0.5)
        this.sparks.flash(at.clone().add(UP), [0.3, 0.45, 1], 9, 7, 0.3)
        this._kick = 4
        this._emit('chomp', { at })
        continue
      }
      b.bounceBack(swurm.head.position, 3)
      swurm.knockBack(b.pos, 3)
      if (this.now < (this._hitUntil.get(swurm) ?? 0)) continue
      this._hitUntil.set(swurm, this.now + HIT_COOLDOWN)
      const at = b.pos.clone().lerp(swurm.head.position, 0.5)
      this.sparks.burst(at, SLIME, 60, 12, 1.2)
      this.sparks.ring(at, SLIME, 4, 0.4)
      this._shake = 0.6
      this._emit('hit', { at })
    }
  }

  render() {
    this.post.render(this.scene, this.camera, this.now)
  }
}
