// Slock of Steel going through five walls, at any moment you like: show(t) draws the picture `t` seconds in, forwards or
// back, so the page can run time with the scroll. Nothing here remembers the last picture.
import * as THREE from 'three'
import { mazeMaterial, reflectOnly, srgb } from './look.js'
import { dice } from './city.js'

const SPEED = 16                 // tiles a second
const FROM = 15.4, STOP = 28     // columns: where it's seen first, and where the last wall stops it
const FALL = 24
const CHUNKS = 5                 // each wall breaks into this many cubed ...
const SPARKS = 46, PUFFS = 13    // ... with this many sparks, and puffs of dust
const STEEL_FIT = 1 / 0.404      // the steel pickup, scaled up to a block (jelly.gd)
const UP = new THREE.Vector3(0, 1, 0)

export class Smash extends THREE.Group {
  /** `section`: the first one; `loose`: the walls it goes through, in order, as [col, row]. */
  constructor(section, loose, assets) {
    super()
    const roll = dice(7)
    const rnd = (a, b) => a + (b - a) * roll()
    this.section = section
    this.walls = loose.map(([col, row]) => {
      const at = section.tileCentre(col, row)
      const block = assets.block.clone(true)
      const looks = {}
      block.traverse((o) => {
        if (!o.isMesh) return
        o.material = looks[o.material.name] ??= mazeMaterial(assets.textures[o.material.name], o.material.name)
        o.castShadow = o.receiveShadow = true
      })
      block.position.copy(at)
      this.add(block)
      return { at, block, when: (col - 1 - FROM) / SPEED }
    })
    this.row = loose[0][1]
    this.over = (STOP - FROM) / SPEED

    this.steel = assets.models.steel.clone(true)
    this.steel.scale.setScalar(STEEL_FIT * section.tile)
    this.steel.traverse((o) => { if (o.isMesh) o.castShadow = true })
    this.steel.visible = false
    this.add(this.steel)

    // The chunks: they fill the wall until it breaks, then each flies its own way.
    const chunk = new THREE.IcosahedronGeometry(0.62, 0)
    const p = chunk.attributes.position
    for (let i = 0; i < p.count; i++) { // knocked out of true (the same corner the same way each time)
      const k = Math.sin(p.getX(i) * 91.7 + p.getY(i) * 47.3 + p.getZ(i) * 13.9) * 0.16
      p.setXYZ(i, p.getX(i) * (1 + k), p.getY(i) * (1 - k), p.getZ(i) * (1 + k * 0.5))
    }
    chunk.computeVertexNormals()
    const stone = reflectOnly(new THREE.MeshStandardMaterial({ roughness: 0.85, flatShading: true }))
    const n = CHUNKS ** 3
    this.chunks = batch(new THREE.InstancedMesh(chunk, stone, n * loose.length))
    this.chunks.castShadow = this.chunks.receiveShadow = true
    this.bits = []
    const white = srgb(0.74, 0.72, 0.69), grey = srgb(0.3, 0.3, 0.32)
    loose.forEach((_, w) => {
      for (let i = 0; i < n; i++) {
        const home = new THREE.Vector3(i % CHUNKS, Math.floor(i / CHUNKS) % CHUNKS, Math.floor(i / CHUNKS ** 2)).addScalar(0.5).divideScalar(CHUNKS)
          .add(new THREE.Vector3(-0.5, 0, -0.5))
        const size = rnd(0.55, 1.15) / CHUNKS
        // Out of the way it came: hardest from the middle, and anything near an edge goes wide.
        const hard = rnd(0.35, 1) * (1.25 - Math.hypot(home.z, home.y - 0.45))
        const out = new THREE.Vector3(3 + 13 * hard, rnd(0.5, 3) + 8.5 * home.y * hard + 2.5 * roll(), home.z * rnd(5, 15) + rnd(-1, 1))
        const colour = (home.y > 0.7 ? white : grey).clone().multiplyScalar(rnd(0.75, 1.15))
        this.chunks.setColorAt(this.bits.length, colour)
        this.bits.push({ w, home, size, out, spin: new THREE.Vector3(rnd(-1, 1), rnd(-1, 1), rnd(-1, 1)).normalize(), turn: rnd(3, 19), late: (home.x + 0.5) * 0.02 })
      }
    })

    this.sparks = batch(new THREE.InstancedMesh(new THREE.BoxGeometry(), new THREE.MeshBasicMaterial({ fog: false,
      transparent: true, blending: THREE.AdditiveBlending, depthWrite: false }), SPARKS * loose.length))
    this.sparks.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(SPARKS * loose.length * 3), 3)
    this.hot = loose.flatMap((_, w) => Array.from({ length: SPARKS }, () => ({ w,
      out: new THREE.Vector3(rnd(2, 20), rnd(-1, 11), rnd(-10, 10)), life: rnd(0.25, 0.8), thick: rnd(0.02, 0.05), k: rnd(0.6, 1.5) })))

    this.puffs = batch(new THREE.InstancedMesh(new THREE.PlaneGeometry(1, 1), new THREE.ShaderMaterial({ transparent: true, depthWrite: false,
      vertexShader: `attribute float thick; varying vec2 vUv; varying float vThick;
        void main() {
          vUv = uv * 2.0 - 1.0; vThick = thick;
          vec4 at = modelViewMatrix * instanceMatrix * vec4(0.0, 0.0, 0.0, 1.0);
          at.xy += position.xy * length(instanceMatrix[0].xyz);
          gl_Position = projectionMatrix * at;
        }`,
      fragmentShader: `varying vec2 vUv; varying float vThick;
        void main() { float d = max(0.0, 1.0 - length(vUv)); gl_FragColor = vec4(vec3(0.21, 0.165, 0.14), vThick * d * d * (3.0 - 2.0 * d)); }` }), PUFFS * loose.length))
    this.puffs.geometry.setAttribute('thick', new THREE.InstancedBufferAttribute(new Float32Array(PUFFS * loose.length), 1))
    this.dust = loose.flatMap((_, w) => Array.from({ length: PUFFS }, () => ({ w, out: new THREE.Vector3(rnd(0.4, 3), rnd(0.2, 1.5), rnd(-1.5, 1.5)),
      big: rnd(0.9, 2), k: rnd(0.35, 0.75) })))

    // The air it pushes ahead of it: a ring standing across its way at each wall.
    this.rings = loose.map((_, w) => {
      const ring = new THREE.Mesh(new THREE.PlaneGeometry(2, 2).rotateY(Math.PI / 2), new THREE.ShaderMaterial({
        transparent: true, depthWrite: false, side: THREE.DoubleSide, blending: THREE.AdditiveBlending, uniforms: { t: { value: 0 } },
        vertexShader: 'varying vec2 vUv; void main() { vUv = uv; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
        fragmentShader: `uniform float t; varying vec2 vUv;
          void main() {
            float d = length(vUv - 0.5) * 2.0, r = 1.0 - pow(1.0 - t, 3.0), w = mix(0.2, 0.04, t);
            gl_FragColor = vec4(vec3(1.1, 0.75, 0.5) * smoothstep(r - w, r, d) * (1.0 - smoothstep(r, r + 0.012, d)) * (1.0 - t), 1.0);
          }`,
      }))
      ring.position.copy(this.walls[w].at).add(new THREE.Vector3(-0.4, 0.6, 0))
      ring.scale.setScalar(2.1)
      ring.visible = false
      this.add(ring)
      return ring
    })
    this.add(this.chunks, this.sparks, this.puffs)
    this.at = new THREE.Vector3()  // where Slock of Steel is
    this.blow = 0                  // how fresh the last hit is, 1..0
    this.away()
  }

  /** The picture `t` seconds in. */
  show(t) {
    const { section } = this
    const col = Math.min(STOP, FROM + SPEED * Math.max(0, t))
    this.at.copy(section.tileCentre(STOP, this.row)).x = (col - section.centre) * section.tile
    this.steel.visible = true
    this.steel.position.copy(this.at).y += section.tile * 0.52
    this.blow = 0
    const since = this.walls.map((wall, w) => {
      const s = t - wall.when
      wall.block.visible = s < 0
      const ring = this.rings[w]
      ring.visible = s > 0 && s < 0.3
      ring.material.uniforms.t.value = THREE.MathUtils.clamp(s / 0.3, 0, 1)
      if (s >= 0) this.blow = Math.max(this.blow, Math.exp(-s * 7))
      return s
    })
    const m = new THREE.Matrix4(), q = new THREE.Quaternion(), at = new THREE.Vector3(), size = new THREE.Vector3()
    this.bits.forEach((b, i) => {
      const s = Math.max(0, since[b.w] - b.late)
      if (since[b.w] < 0) return this.chunks.setMatrixAt(i, m.makeScale(0, 0, 0))
      // Up and over, down to the floor, then it skids to a stop.
      const low = b.size * 0.4
      const lands = (b.out.y + Math.sqrt(b.out.y ** 2 + 2 * FALL * Math.max(0, b.home.y - low))) / FALL
      const air = Math.min(s, lands)
      const skid = (1 - Math.exp(-5 * Math.max(0, s - lands))) / 5 * 0.45
      at.copy(this.walls[b.w].at)
      at.x += b.home.x + b.out.x * (air + skid)
      at.y += Math.max(low, b.home.y + b.out.y * air - FALL * air * air / 2)
      at.z += b.home.z + b.out.z * (air + skid)
      q.setFromAxisAngle(b.spin, b.turn * (air + skid))
      this.chunks.setMatrixAt(i, m.compose(at, q, size.setScalar(b.size)))
    })
    this.chunks.instanceMatrix.needsUpdate = true

    const x = new THREE.Vector3(), y = new THREE.Vector3(), z = new THREE.Vector3()
    this.hot.forEach((b, i) => {
      const s = since[b.w]
      const left = s > 0 ? 1 - (s / b.life) ** 2 : 0
      if (left <= 0) return this.sparks.setMatrixAt(i, m.makeScale(0, 0, 0))
      const slow = (1 - Math.exp(-2 * s)) / 2
      at.copy(this.walls[b.w].at).add(new THREE.Vector3(-0.5, 0.45, 0)).addScaledVector(b.out, slow)
      at.y = Math.max(0.03 + this.walls[b.w].at.y, at.y - 9 * s * s)
      y.copy(b.out).multiplyScalar(Math.exp(-2 * s)).y -= 18 * s
      const speed = y.length()
      y.normalize()
      x.crossVectors(y, UP).normalize()
      z.crossVectors(x, y)
      m.makeBasis(x.multiplyScalar(b.thick * left), y.multiplyScalar(0.05 + speed * 0.035), z.multiplyScalar(b.thick * left)).setPosition(at)
      this.sparks.setMatrixAt(i, m)
      this.sparks.instanceColor.setXYZ(i, 2.6 * b.k * left, 1.05 * b.k * left, 0.25 * b.k * left)
    })
    this.sparks.instanceMatrix.needsUpdate = this.sparks.instanceColor.needsUpdate = true

    const { thick } = this.puffs.geometry.attributes
    this.dust.forEach((b, i) => {
      const s = since[b.w]
      const age = THREE.MathUtils.clamp(s / 1.9, 0, 1)
      thick.setX(i, s < 0 ? 0 : b.k * Math.min(1, s * 14) * (1 - age) ** 1.5)
      at.copy(this.walls[b.w].at).add(new THREE.Vector3(0, 0.4, 0)).addScaledVector(b.out, 1 - Math.exp(-2.4 * Math.max(0, s)))
      this.puffs.setMatrixAt(i, m.makeScale(b.big * (0.5 + 1.6 * age), 1, 1).setPosition(at))
    })
    thick.needsUpdate = this.puffs.instanceMatrix.needsUpdate = true
    for (const o of [this.chunks, this.sparks, this.puffs]) o.visible = since[0] >= 0
  }

  /** The walls as they were, and nobody here. */
  away() {
    for (const { block } of this.walls) block.visible = true
    for (const o of [this.steel, this.chunks, this.sparks, this.puffs, ...this.rings]) o.visible = false
  }
}

function batch(mesh) {
  mesh.frustumCulled = false
  return mesh
}
