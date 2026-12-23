// Everything that flies off when something happens (sparks.gd): sparks drawn out along the way they're going, shockwave
// rings, and flashes of light.
import * as THREE from 'three'

const MOST = 900
const rnd = (a, b) => a + (b - a) * Math.random()
const UP = new THREE.Vector3(0, 1, 0)

export class Sparks extends THREE.Group {
  constructor() {
    super()
    this.bits = new THREE.InstancedMesh(new THREE.BoxGeometry(), new THREE.MeshBasicMaterial({ fog: false, transparent: true,
      blending: THREE.AdditiveBlending, depthWrite: false }), MOST)
    this.bits.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(MOST * 3), 3)
    this.bits.frustumCulled = false
    this.bits.count = 0
    this.add(this.bits)
    this.live = []
    this.rings = Array.from({ length: 6 }, () => {
      const ring = new THREE.Mesh(new THREE.PlaneGeometry(2, 2).rotateX(-Math.PI / 2), new THREE.ShaderMaterial({
        transparent: true, depthWrite: false, side: THREE.DoubleSide, blending: THREE.AdditiveBlending,
        uniforms: { tint: { value: new THREE.Color() }, t: { value: 0 } },
        vertexShader: 'varying vec2 vUv; void main() { vUv = uv; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
        fragmentShader: `uniform vec3 tint; uniform float t; varying vec2 vUv;
          void main() {
            float d = length(vUv - 0.5) * 2.0;
            float r = 1.0 - pow(1.0 - t, 3.0);
            float w = mix(0.16, 0.03, t);
            float a = smoothstep(r - w, r, d) * (1.0 - smoothstep(r, r + 0.012, d)) * (1.0 - t);
            gl_FragColor = vec4(tint * 0.55 * a, 1.0);
          }`,
      }))
      ring.visible = false
      this.add(ring)
      return ring
    })
    // (Always there, at nothing: a light that comes and goes makes every material compile again.)
    this.lamps = Array.from({ length: 2 }, () => {
      const lamp = new THREE.PointLight(0xffffff, 0, 10, 1.4)
      this.add(lamp)
      return lamp
    })
    this._ring = this._lamp = 0
  }

  spark(at, vel, color, life, thick, fall = 22, stretch = 0.035) {
    if (this.live.length >= MOST) this.live.shift()
    this.live.push({ at: at.clone(), vel: vel.clone(), color, life, thick, fall, stretch, age: 0 })
  }

  burst(at, color, count, speed, size = 1, way = null, life = 0.6) {
    for (let i = 0; i < count; i++) {
      const dir = new THREE.Vector3(rnd(-1, 1), rnd(-0.2, 1.3), rnd(-1, 1)).normalize()
      if (way) dir.multiplyScalar(0.75).add(way).normalize()
      const k = rnd(0.6, 1.4)
      this.spark(at.clone().addScaledVector(dir, 0.15 * size), dir.clone().multiplyScalar(speed * rnd(0.3, 1)),
        color.map((c) => c * k), life * rnd(0.5, 1.2), rnd(0.02, 0.055) * size)
    }
  }

  ring(at, color, radius, life = 0.5) {
    const ring = this.rings[this._ring++ % this.rings.length]
    ring.position.copy(at)
    ring.scale.setScalar(radius)
    ring.material.uniforms.tint.value.setRGB(...color)
    Object.assign(ring.userData, { age: 0, life })
    ring.visible = true
  }

  flash(at, color, power, reach, life = 0.25) {
    const lamp = this.lamps[this._lamp++ % this.lamps.length]
    lamp.position.copy(at)
    lamp.color.setRGB(...color)
    lamp.distance = reach
    Object.assign(lamp.userData, { age: 0, life, power: power * 4 })
  }

  update(dt) {
    const { bits } = this
    const x = new THREE.Vector3(), y = new THREE.Vector3(), z = new THREE.Vector3(), m = new THREE.Matrix4()
    this.live = this.live.filter((s) => (s.age += dt) < s.life)
    this.live.forEach((s, i) => {
      if (s.fall) {
        s.vel.y -= s.fall * dt
        s.vel.multiplyScalar(Math.exp(-2.2 * dt))
      }
      s.at.addScaledVector(s.vel, dt)
      const left = 1 - (s.age / s.life) ** 2
      const speed = s.vel.length()
      y.copy(s.vel).normalize()
      x.crossVectors(y, Math.abs(y.y) > 0.9 ? new THREE.Vector3(1, 0, 0) : UP).normalize()
      z.crossVectors(x, y)
      const thick = s.thick * left
      m.makeBasis(x.multiplyScalar(thick), y.multiplyScalar(thick + speed * s.stretch), z.multiplyScalar(thick)).setPosition(s.at)
      bits.setMatrixAt(i, m)
      bits.instanceColor.setXYZ(i, s.color[0] * left, s.color[1] * left, s.color[2] * left)
    })
    bits.count = this.live.length
    bits.instanceMatrix.needsUpdate = bits.instanceColor.needsUpdate = true
    for (const ring of this.rings) {
      if (!ring.visible) continue
      const t = (ring.userData.age += dt) / ring.userData.life
      ring.material.uniforms.t.value = Math.min(t, 1)
      ring.visible = t < 1
    }
    for (const lamp of this.lamps) {
      if (!lamp.userData.life) continue
      const left = Math.max(0, 1 - (lamp.userData.age += dt) / lamp.userData.life)
      lamp.intensity = lamp.userData.power * left * left
    }
  }
}

/** The light Slock leaves behind it at speed (rush.gd's trail, trail.gdshader). */
export class Trail extends THREE.Mesh {
  constructor(points = 64) {
    const g = new THREE.BufferGeometry()
    g.setAttribute('position', new THREE.BufferAttribute(new Float32Array(points * 6), 3))
    g.setAttribute('uv', new THREE.BufferAttribute(new Float32Array(points * 4), 2))
    g.setAttribute('hot', new THREE.BufferAttribute(new Float32Array(points * 2), 1))
    const index = []
    for (let i = 0; i < points - 1; i++) index.push(i * 2, i * 2 + 1, i * 2 + 2, i * 2 + 1, i * 2 + 3, i * 2 + 2)
    g.setIndex(index)
    super(g, new THREE.ShaderMaterial({
      transparent: true, depthWrite: false, side: THREE.DoubleSide, blending: THREE.AdditiveBlending,
      vertexShader: 'attribute float hot; varying vec2 vUv; varying float vHot; void main() { vUv = uv; vHot = hot; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
      fragmentShader: `varying vec2 vUv; varying float vHot;
        void main() {
          float off = abs(vUv.x - 0.5) * 2.0;
          float line = smoothstep(0.7, 0.86, off) * (1.0 - smoothstep(0.9, 1.0, off));
          float fade = pow(max(0.0, 1.0 - vUv.y), 1.6);
          vec3 hot = mix(vec3(1.0, 0.1, 0.04), vec3(1.0, 0.75, 0.5), pow(max(0.0, 1.0 - vUv.y), 6.0) * 0.6);
          gl_FragColor = vec4(hot * (line * 3.2 + 0.4 * (1.0 - off * 0.5)) * fade * vHot, 1.0);
        }`,
    }))
    this.frustumCulled = false
    this.most = points
    this.points = []
  }

  update(now, feet, wide, hot) {
    const ps = this.points
    const last = ps.at(-1)
    if (last && last.at.distanceTo(feet) > 2) ps.length = 0
    if (!ps.length || ps.at(-1).at.distanceTo(feet) > 0.2) ps.push({ at: feet.clone(), born: now, hot })
    while (ps.length && (now - ps[0].born > 0.42 || ps.length > this.most - 1)) ps.shift()
    const n = ps.length
    this.visible = n > 1
    if (n < 2) return
    const { position, uv, hot: heat } = this.geometry.attributes
    for (let i = 0; i <= n; i++) {
      const p = i === n ? { at: feet, born: now, hot } : ps[i]
      const side = (i >= n - 1 ? feet : ps[i + 1].at).clone().sub(ps[Math.max(0, i - 1)].at).setY(0).normalize().cross(UP).multiplyScalar(wide)
      for (const s of [0, 1]) {
        const k = i * 2 + s
        const at = p.at.clone().addScaledVector(side, s * 2 - 1)
        position.setXYZ(k, at.x, at.y, at.z)
        uv.setXY(k, s, Math.min(1, (now - p.born) / 0.42))
        heat.setX(k, p.hot)
      }
    }
    position.needsUpdate = uv.needsUpdate = heat.needsUpdate = true
    this.geometry.setDrawRange(0, n * 6)
  }
}
