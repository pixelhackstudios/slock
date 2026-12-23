// The game's controller (intro.gd), floating in front of the camera. Its left stick moves with the hand that's playing
// behind it, and if the visitor has a real one plugged in, it does whatever theirs does.
import * as THREE from 'three'
import { JELLY, Jelly } from './jelly.js'

const FAR = 10.5                 // from the camera
const LEANS = 24 * Math.PI / 180 // a stick pushed all the way
const PRESS = { button_a: 0, button_b: 1, button_x: 2, button_y: 3 } // (the standard gamepad's button numbers)

export class Pad extends THREE.Group {
  constructor(model, assets, frame) {
    super()
    this.model = model
    this.parts = {}
    this.homes = {}
    this.looks = {}
    model.traverse((o) => {
      if (o.name) {
        this.parts[o.name] = o
        this.homes[o.name] = o.position.clone()
      }
      if (!o.isMesh) return
      o.castShadow = false
      o.material.fog = false
      const look = (this.looks[o.material.name] ??= o.material)
      look.userData.glow ??= look.emissiveIntensity
      look.userData.color ??= look.color.clone()
      o.material = look
    })
    const badge = new Jelly(assets.jelly, JELLY.slock, frame, true, false)
    badge.scale.setScalar(0.165)
    badge.position.set(0, 0.17, 0.15)
    badge.wobbles = false
    model.add(badge)
    this.add(model)
    this.visible = false
    this.shown = 0
    this.lit = 0
    this.lean = new THREE.Vector2()
    this.using = {}      // which controls the visitor's own controller is using
    this.stick = new THREE.Vector2()
  }

  /** `hand`: the stick of whoever's playing; `real`: the visitor's Gamepad, or null; `up`: 0..1, how far it's come up;
   *  `at`: where it sits, from the camera; `size`: how big. */
  update(dt, now, camera, { hand, real, up, at, size, lamps }) {
    this.shown += (up - this.shown) * (1 - Math.exp(-dt / 0.14))
    this.visible = this.shown > 0.004
    if (!this.visible) return
    const axis = (i) => (Math.abs(real?.axes[i] ?? 0) > 0.12 ? real.axes[i] : 0)
    const held = (i) => real?.buttons[i]?.value ?? 0
    const left = new THREE.Vector2(axis(0), -axis(1))
    const right = new THREE.Vector2(axis(2), -axis(3))
    this.using = { tilt: left.length() > 0, look: right.length() > 0, fire: held(0) > 0, stop: held(1) > 0, brake: held(7) > 0.05, pause: held(9) > 0 }
    if (!left.length()) left.copy(hand)
    this.stick.lerp(left, 1 - Math.exp(-dt / 0.05))
    this.lean.lerp(this.stick, 1 - Math.exp(-dt / 0.16))
    this.lit += ((real ? 1 : 0.72) - this.lit) * (1 - Math.exp(-dt / 0.2))

    const rise = 1 - (1 - this.shown) ** 3
    this.position.set(at[0], at[1] - 3.2 * (1 - rise) + 0.03 * Math.sin(now * 1.3), -FAR).applyMatrix4(camera.matrixWorld)
    this.quaternion.copy(camera.quaternion).multiply(new THREE.Quaternion().setFromEuler(
      new THREE.Euler((14 - this.lean.y * 8) * Math.PI / 180, this.lean.x * 11 * Math.PI / 180, -this.lean.x * 4 * Math.PI / 180)))
    this.scale.setScalar(size)

    const { parts, homes, looks } = this
    const sink = (part, x, y, z, k) => parts[part].position.copy(homes[part]).add(new THREE.Vector3(x, y, z).multiplyScalar(k))
    parts.stick_l.rotation.set(-this.stick.y * LEANS, this.stick.x * LEANS, 0)
    parts.stick_r.rotation.set(-right.y * LEANS, right.x * LEANS, 0)
    sink('stick_l', 0, 0, -0.02, held(10))
    sink('stick_r', 0, 0, -0.02, held(11))
    for (const [part, i] of Object.entries(PRESS)) sink(part, 0, 0, -0.022, held(i))
    sink('bumper_l', 0, -0.02, 0, held(4))
    sink('bumper_r', 0, -0.02, 0, held(5))
    parts.trigger_l.rotation.x = -0.6 * held(6)
    parts.trigger_r.rotation.x = -0.6 * held(7)
    parts.dpad.rotation.set((held(13) - held(12)) * 0.16, (held(15) - held(14)) * 0.16, 0)

    for (const look of Object.values(looks)) {
      look.color.copy(look.userData.color).multiplyScalar(0.42 + 0.58 * this.lit)
      look.emissiveIntensity = look.userData.glow * this.lit
    }
    looks.pad_seam.emissiveIntensity *= 1.5 + 0.35 * Math.sin(now * 2.1)
    looks.pad_A.emissiveIntensity = this.lit * (0.5 + 2.2 * (0.5 + 0.5 * Math.cos(now * 5.6)) ** 3)

    // Its own two lights, warm and cool.
    const light = (lamp, x, y, z, color, power, reach) => {
      lamp.position.set(at[0] + x, at[1] + y, z - FAR).applyMatrix4(camera.matrixWorld)
      lamp.color.setRGB(...color)
      lamp.intensity = power * rise
      lamp.distance = reach
    }
    light(lamps[0], -1.6 * size, 1.5 * size, 2.6 * size, [1, 0.86, 0.72], 2.6 * size, 9 * size)
    light(lamps[1], 2.2 * size, 0.7 * size, 1.4 * size, [0.12, 0.35, 1], 5 * size, 8 * size)
  }

  /** Where one of its parts is on the page, in pixels. */
  on(part, camera, width, height, off = [0, 0, 0]) {
    const p = this.parts[part].localToWorld(new THREE.Vector3(...off)).project(camera)
    return [(p.x + 1) / 2 * width, (1 - p.y) / 2 * height]
  }
}
