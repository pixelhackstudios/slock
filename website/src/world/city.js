// The dark city round the course (night.gd, megablocks.gdshader): concrete megablocks, here and there a lit channel with
// pulses of light running along it.
import * as THREE from 'three'
import { srgb } from './look.js'

const PERIOD = 150, BLOCKS = 190, GRID = 3, COURSE = 27, SIDE = 70, UNDER = -20, CLIMB = 1 / 24

export function dice(seed) { // mulberry32
  return () => {
    seed = (seed + 0x6d2b79f5) | 0
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

export function city(clock) {
  const roll = dice(11)
  const range = (a, b) => a + (b - a) * roll()
  const snap = (v) => Math.round(v / GRID) * GRID
  const mesh = new THREE.InstancedMesh(new THREE.BoxGeometry(), look(clock), BLOCKS * 3)
  const id = new Float32Array(BLOCKS * 3)
  const m = new THREE.Matrix4()
  for (let k = 0; k < BLOCKS; k++) {
    const size = new THREE.Vector3(snap(range(3, 11)), 60, snap(range(3, 11)))
    const x = snap(range(-SIDE, SIDE))
    const z = -snap(range(0, PERIOD))
    let top = UNDER - range(0, 8)
    if (Math.abs(x) - size.x / 2 > COURSE) top = Math.abs(x) < 45 ? range(-15, 0) : range(-9, 14)
    const own = roll()
    top += own * 0.4
    for (let r = 0; r < 3; r++) {
      const n = r - 1
      m.makeScale(size.x - own * 0.3, size.y, size.z - own * 0.3).setPosition(x, top - 30 + Math.max(0, n * PERIOD * CLIMB), z - n * PERIOD)
      mesh.setMatrixAt(k + r * BLOCKS, m)
      id[k + r * BLOCKS] = own
    }
  }
  mesh.geometry.setAttribute('own', new THREE.InstancedBufferAttribute(id, 1))
  mesh.frustumCulled = false
  return mesh
}

function look(clock) {
  return new THREE.ShaderMaterial({
    fog: true,
    uniforms: { ...THREE.UniformsUtils.clone(THREE.UniformsLib.fog), time: clock,
      sky: { value: srgb(0.5, 0.62, 0.85).multiplyScalar(0.24) }, sun: { value: srgb(1, 0.8, 0.6).multiplyScalar(0.75) },
      sunWay: { value: new THREE.Vector3(0, 0, 1).applyEuler(new THREE.Euler(-42 * Math.PI / 180, 48 * Math.PI / 180, 0, 'YXZ')) } },
    vertexShader: /* glsl */ `
      attribute float own;
      varying vec3 vAt;
      varying vec3 vFacing;
      flat varying float vOwn;
      #include <fog_pars_vertex>
      void main() {
        vec4 at = modelMatrix * instanceMatrix * vec4(position, 1.0);
        vAt = at.xyz;
        vFacing = normal;
        vOwn = own;
        vec4 mvPosition = viewMatrix * at;
        gl_Position = projectionMatrix * mvPosition;
        #include <fog_vertex>
      }`,
    fragmentShader: /* glsl */ `
      uniform float time;
      uniform vec3 sky, sun, sunWay;
      varying vec3 vAt;
      varying vec3 vFacing;
      flat varying float vOwn;
      #include <fog_pars_fragment>
      float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
      // A thin line that fades, rather than breaking up into dots, where it's thinner than a pixel.
      float line(float d, float px) {
        float w = max(0.03, px * 0.75);
        return (1.0 - smoothstep(w - px * 0.75, w + px * 0.75, d)) * min(1.0, 0.03 / w);
      }
      void main() {
        vec3 a = abs(vFacing);
        bool top = a.y > 0.5;
        vec2 uv = (top ? vAt.xz : (a.x > 0.5 ? vAt.zy : vAt.xy)) / 3.0;
        vec2 off = abs(fract(uv) - 0.5);
        float fine = max(fwidth(uv.x), fwidth(uv.y));
        float seam = smoothstep(0.485 - fine, 0.495, max(off.x, off.y)) * min(1.0, 0.03 / fine);
        float shade = hash(floor(uv) + vOwn * 17.0);
        vec3 albedo = vec3(0.03, 0.032, 0.037) * (0.75 + 0.5 * shade) * (1.0 - 0.7 * seam);
        float lit = hash(vec2(floor(uv.y), vOwn * 91.0));
        float channel = top ? 0.0 : step(0.86, lit) * line(abs(fract(uv.y) - 0.5), fwidth(uv.y));
        float way = lit > 0.93 ? 1.0 : -1.0;
        float pulse = pow(fract(uv.x * 0.18 + way * time * 1.3 + vOwn * 7.0), 7.0);
        vec3 hue = vOwn > 0.72 ? vec3(0.15, 0.6, 1.0) : vec3(1.0, 0.46, 0.1);
        gl_FragColor = vec4(albedo * (sky + sun * max(0.0, dot(normalize(vFacing), sunWay))) + hue * channel * (1.3 + 5.0 * pulse), 1.0);
        #include <fog_fragment>
      }`,
  })
}
