// The top of the page: the SLOCK logo standing on the maze's own blocks in front of the course, with Slock in its O, and
// the dive through the O into the maze (intro.gd). The dive follows the scroll.
import * as THREE from 'three'
import { JELLY, Jelly } from './jelly.js'
import { mazeMaterial, reflectOnly, srgb } from './look.js'
import { SectionView } from './section.js'

const LOGO = 2.15, HALF_WORD = 2.55, O_AT = new THREE.Vector3(2.48, 0.5, 0), IN_O = 0.44
const FIRST_DROP = 0.35, DROP_GAP = 0.12, DROP = 0.24, JUMP_IN = 0.26
const VIEW = 30, DIVE_VIEW = 84
const LEAP_AT = 0.08, LEAP_LANDS = 0.92
const WARM = srgb(1, 0.5, 0.15), COOL = srgb(0.25, 0.6, 1), GLOW = srgb(1, 0.08, 0.05)
const EMBER = [2.4, 0.75, 0.12], RED = [2.2, 0.06, 0.06]
const Y = new THREE.Vector3(0, 1, 0)
const clamp = THREE.MathUtils.clamp, lerp = THREE.MathUtils.lerp, smooth = THREE.MathUtils.smoothstep
const rnd = (a, b) => a + (b - a) * Math.random()

export class Stage extends THREE.Group {
  constructor(assets, frame, sparks) {
    super()
    this.sparks = sparks
    const { items, rows, scene } = assets.stage
    const blocks = new THREE.Group()
    blocks.position.z = 18
    Object.assign(blocks, { items, tile: 1, frame, slots: new Map(), key: (c, r) => `${c},${r}` })
    const looks = {}
    scene.traverse((o) => {
      if (!o.isMesh) return
      const set = o.material.name
      o.material = looks[set] ??= mazeMaterial(assets.textures[set], set)
      o.castShadow = o.receiveShadow = set !== 'brink'
    })
    blocks.add(scene)
    SectionView.prototype._addOrbs.call(blocks, [24, 16])
    this.add(blocks)
    this.foot = new THREE.Vector3(0, 1, 18 + rows[3] + 0.1)
    this.o = O_AT.clone().sub(new THREE.Vector3(HALF_WORD, 0, 0)).multiplyScalar(LOGO).add(this.foot)

    const logo = assets.models.logo
    logo.scale.setScalar(LOGO)
    logo.position.copy(this.foot).x -= HALF_WORD * LOGO
    const stone = concrete()
    this.letters = [...'SLOCK'].map((c) => logo.getObjectByName(`letter_${c}`))
    for (const letter of this.letters) letter.traverse((o) => {
      if (!o.isMesh) return
      o.material = stone
      o.castShadow = o.receiveShadow = true
    })
    this.add(logo)
    this.jelly = new Jelly(assets.jelly, JELLY.slock, frame, true)
    this.jelly.visible = false
    this.add(this.jelly)
    // (On their own, so they stay when the stage goes: when the number of lights changes, every material compiles again.)
    this.lamps = new THREE.Group()
    for (let i = 0; i < 3; i++) this.lamps.add(new THREE.PointLight(0xffffff, 0, 1, 1.2))
    this.red = this.lamps.children[2]
    this._light()

    this.clock = 0
    this.down = 0
    this.inside = false
    this.shaking = 0
    this.lean = new THREE.Vector2()
    this.want = new THREE.Vector2()    // where the visitor's hand leans the view, -1..1
    this.at = new THREE.Vector3()
    this.rot = new THREE.Quaternion()
    this.fov = VIEW
  }

  // Warm light on one side, cool on the other. (The controller borrows these lamps further down the page.)
  _light() {
    const [warm, cool, red] = this.lamps.children
    const set = (lamp, x, color, power, reach) => {
      lamp.position.set(x, 3.8, this.foot.z - 1.6)
      lamp.color.copy(color)
      lamp.intensity = power
      lamp.distance = reach
    }
    set(warm, -8.5, WARM, 7, 11)
    set(cool, 8.5, COOL, 7, 11)
    set(red, 0, GLOW, 0, 7)
  }

  /** Have it all standing already. */
  stand() { this.clock = 5 }

  // The letters slam down, and Slock jumps into the O after them.
  _build(diving) {
    const { letters, sparks, clock } = this
    if (diving) this.clock = Math.max(clock, 5)
    letters.forEach((letter, i) => {
      const t = clamp((this.clock - FIRST_DROP - i * DROP_GAP) / DROP, 0, 1)
      letter.position.y = 4.5 * (1 - t * t)
      letter.visible = t > 0
      if (t < 1 || i < this.down) return
      this.down = i + 1
      if (clock >= 5) return
      this.shaking = Math.max(this.shaking, 0.55)
      const at = letter.getWorldPosition(new THREE.Vector3()).add(new THREE.Vector3(0, 0.05, 0.25 * LOGO))
      sparks.burst(at, EMBER, 34, 9, 1.2, new THREE.Vector3(0, 0.5, 1))
      for (const side of [-1, 1]) {
        sparks.burst(at.clone().add(new THREE.Vector3(side * 0.4 * LOGO, 0, 0)), EMBER, 14, 7, 1, new THREE.Vector3(side, 0.4, 0.6))
      }
    })
    if (this.inside) return
    const jump = (this.clock - FIRST_DROP - letters.length * DROP_GAP - DROP) / JUMP_IN
    if (jump < 0) return
    this.jelly.visible = true
    if (jump < 1) {
      this.jelly.position.copy(this.o).add(new THREE.Vector3(0, 2.4 * Math.sin(jump * Math.PI) * (1 - jump), 12 * (1 - jump)))
      return
    }
    this.inside = true
    if (this.clock >= 5) return
    this.jelly.hit(new THREE.Vector3(0, 0, 1), 16)
    this.shaking = 0.9
    sparks.burst(this.o.clone().add(new THREE.Vector3(0, 0, 0.5)), RED, 70, 13, 1.4, new THREE.Vector3(0, 0.2, 1))
    sparks.flash(this.o.clone().add(new THREE.Vector3(0, 0.5, 2)), [1, 0.25, 0.15], 12, 11, 0.5)
  }

  /** `t`: how far through the dive the page is, 0..1; `speed`: how fast it's going (dives a second); `home`: the
   *  game's camera and Slock's place in the maze. Leaves the camera's place in `at`, `rot` and `fov`. */
  update(dt, t, speed, aspect, home) {
    this.clock += dt
    this.shaking = Math.max(0, this.shaking - 2.4 * dt)
    this._build(t > 0.02)

    // Waiting: the view drifts, and swings round the logo with the visitor's hand. A narrow screen stands further off.
    this.lean.lerp(this.want, 1 - Math.exp(-dt / 0.14))
    const narrow = Math.max(1, 1.24 / aspect)
    const wide = narrow > 1 ? lerp(VIEW, 46, clamp((narrow - 1) / 1.2, 0, 1)) : VIEW
    const back = narrow * Math.tan(VIEW * Math.PI / 360) / Math.tan(wide * Math.PI / 360)
    const look = new THREE.Vector3(0, -0.6 - (narrow > 1 ? 1.2 * back : 0), 0)
    const swing = new THREE.Quaternion().setFromAxisAngle(Y, THREE.MathUtils.degToRad(this.lean.x * 9 + 1.6 * Math.sin(this.clock * 0.31)))
      .multiply(new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(1, 0, 0), THREE.MathUtils.degToRad(-this.lean.y * 6 + 0.7 * Math.sin(this.clock * 0.23))))
    const middle = this.foot.clone().add(look)
    const from = new THREE.Vector3(0, 4.6 * back + 0.6, 19.5 * back).applyQuaternion(swing).add(middle)
    const up = Y.clone().applyAxisAngle(new THREE.Vector3(0, 0, 1), THREE.MathUtils.degToRad(this.lean.x * 3))
    const facing = new THREE.Quaternion().setFromRotationMatrix(new THREE.Matrix4().lookAt(from, middle, up))

    if (t <= 0) {
      this.at.copy(from)
      this.rot.copy(facing)
      this.fov = wide
    } else {
      // Faster and faster to the O, straight through and low over the maze, then up and back to look down on it.
      const { o } = this
      const v = (x, y, z) => new THREE.Vector3(x, y, z)
      const first = new THREE.CubicBezierCurve3(from, from.clone().lerp(o, 0.4), o.clone().add(v(0, 0, 7)), o)
      const second = new THREE.CubicBezierCurve3(o, o.clone().add(v(0, 1.5, -20)), home.at.clone().add(v(1, -5, -9)), home.at)
      const [a, b] = [first.getLength(), second.getLength()]
      const through = (this.through = a / (a + b))
      const way = t < through ? through * (t / through) ** 2 : 1 - (1 - through) * ((1 - t) / (1 - through)) ** 2
      this.at.copy(way < through ? first.getPointAt(way / through) : second.getPointAt((way - through) / (1 - through)))
      const before = smooth(t, 0, through)
      const after = smooth(t, through, 1)
      this.rot.copy(facing).slerp(new THREE.Quaternion(), before).slerp(home.rot, after)
      this.fov = lerp(lerp(wide, DIVE_VIEW, before * before), home.fov, after)
      this.after = after
      const bump = 1 - Math.abs(t - through) / Math.max(through, 1 - through)
      this.rush = smooth(bump, 0, 0.8) * clamp(0.25 + speed * 1.6, 0, 1)
      // Streaks of light going by, as fast as the page is.
      const ahead = v(0, 0, -1).applyQuaternion(this.rot)
      this._due = Math.min(12, (this._due ?? 0) + speed * bump * dt * 700)
      for (; this._due >= 1; this._due--) {
        const angle = rnd(0, Math.PI * 2)
        const far = rnd(1.6, 7)
        const k = rnd(0.4, 1.2)
        this.sparks.spark(this.at.clone().addScaledVector(ahead, rnd(5, 24)).add(v(Math.cos(angle) * far, Math.sin(angle) * far, 0)),
          ahead.clone().multiplyScalar(-rnd(20, 45)), Math.random() < 0.7 ? [0.5 * k, 0.75 * k, 1.3 * k] : EMBER.map((c) => c * 0.6 * k), 0.3, 0.02, 0, 0.06)
      }
    }
    if (t <= 0) this.rush = this.after = 0
    // What's behind the logo is a little out of focus, until the dive.
    this.focus = [19.9 * back + 3, 16, 1 - smooth(t, 0.02, 0.2)]

    // Slock goes first: out of the O, down into the maze, tumbling.
    const leap = clamp((t - LEAP_AT) / (LEAP_LANDS - LEAP_AT), 0, 1)
    if (this.inside) {
      const resting = this.o.clone().add(new THREE.Vector3(0, 0, 0.16))
      if (leap > 0) {
        new THREE.CubicBezierCurve3(resting, this.o.clone().add(new THREE.Vector3(0, -0.4, -14)),
          home.slock.clone().add(new THREE.Vector3(0, 9, -3)), home.slock).getPoint(leap, this.jelly.position)
        if (speed > 0.05) this.sparks.spark(this.jelly.position, new THREE.Vector3(rnd(-2, 2), rnd(0, 2), 4), RED, 0.4, 0.03)
      } else this.jelly.position.copy(resting)
      this.jelly.rotation.x = -leap * Math.PI * 2
    }
    const size = lerp(IN_O * LOGO, 1, leap)
    this.jelly.scale.set(size, size * lerp(1, 1.1, leap), size)
    this.jelly.step(dt, new THREE.Vector3())
    this._light()
    this.red.position.copy(this.jelly.position).add(new THREE.Vector3(0, -0.1, 1.5))
    this.red.intensity = this.jelly.visible ? 5 : 0
    const jolt = this.shaking ** 2 * 0.22
    this.jolt = [jolt * Math.sin(this.clock * 71), jolt * Math.sin(this.clock * 59 + 1.3)]
  }
}

// The logo's concrete (concrete.gdshader): off-white, blotchy, with dark speckles all through it.
function concrete() {
  const m = new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 0.8 })
  m.onBeforeCompile = (shader) => {
    shader.vertexShader = 'varying vec3 vStone;\n' + shader.vertexShader.replace('#include <begin_vertex>', `#include <begin_vertex>
      vStone = position + vec3(modelMatrix[3].x, 0.0, modelMatrix[3].z) * 3.1;`)
    shader.fragmentShader = /* glsl */ `
      varying vec3 vStone;
      float chance(vec3 p) {
        p = fract(p * vec3(0.1031, 0.1030, 0.0973));
        p += dot(p, p.yxz + 33.33);
        return fract((p.x + p.y) * p.z);
      }
      float lumps(vec3 p) {
        vec3 i = floor(p), f = fract(p);
        f = f * f * (3.0 - 2.0 * f);
        return mix(mix(mix(chance(i), chance(i + vec3(1, 0, 0)), f.x), mix(chance(i + vec3(0, 1, 0)), chance(i + vec3(1, 1, 0)), f.x), f.y),
          mix(mix(chance(i + vec3(0, 0, 1)), chance(i + vec3(1, 0, 1)), f.x), mix(chance(i + vec3(0, 1, 1)), chance(i + vec3(1, 1, 1)), f.x), f.y), f.z);
      }
      ` + shader.fragmentShader
        .replace('#include <color_fragment>', `
          float specks = smoothstep(0.755, 0.83, lumps(vStone * 55.0 + 100.0) * 0.7 + lumps(vStone * 120.0 + 40.0) * 0.3);
          float blotches = lumps(vStone * 5.0 + 7.0) * 0.6 + lumps(vStone * 14.0 + 3.0) * 0.4;
          diffuseColor.rgb = mix(vec3(0.72, 0.70, 0.66) * (0.8 + 0.3 * blotches), vec3(0.09), specks * 0.8);`)
        .replace('#include <roughnessmap_fragment>', 'float roughnessFactor = 0.6 + 0.3 * blotches;')
  }
  return reflectOnly(m)
}
