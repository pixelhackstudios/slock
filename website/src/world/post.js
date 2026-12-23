// From the drawn world to the screen: bloom for what's brighter than white, the smear of speed (rush.gdshader), the
// game's tone curve (Godot's ACES) and its last touch of contrast and colour (night.gd).
import * as THREE from 'three'

const TRIANGLE = /* glsl */ `
  varying vec2 vUv;
  void main() {
    vUv = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2);
    gl_Position = vec4(vUv * 2.0 - 1.0, 0.0, 1.0);
  }`
const LEVELS = 6
// How far out of focus something is, by how far away it is: `lens` is (where the blur starts, over how far it grows, how
// much, how much darker it gets), `clip` the camera's near and far.
const FOCUS = /* glsl */ `
  uniform sampler2D depths; uniform vec4 lens; uniform vec2 clip;
  float softness(vec2 uv) {
    float z = texture2D(depths, uv).x;
    float d = clip.x * clip.y / (clip.y - z * (clip.y - clip.x));
    return smoothstep(lens.x, lens.x + lens.y, d) * lens.z;
  }`

export class Post {
  constructor(renderer) {
    this.renderer = renderer
    this.scaleBehind = 0.4     // how sharp the picture is that jelly bends
    this.shadowsEvery = 1      // frames
    this.frames = 0
    const half = { type: THREE.HalfFloatType }
    this.target = new THREE.WebGLRenderTarget(1, 1, { ...half, samples: 4, stencilBuffer: true })
    this.target.depthTexture = new THREE.DepthTexture(1, 1, THREE.UnsignedInt248Type)
    this.target.depthTexture.format = THREE.DepthStencilFormat
    this.soft = new THREE.WebGLRenderTarget(1, 1, { ...half, depthBuffer: false })
    this.behind = new THREE.WebGLRenderTarget(1, 1, { ...half, stencilBuffer: true })
    this.mips = Array.from({ length: LEVELS }, () => new THREE.WebGLRenderTarget(1, 1, { ...half, depthBuffer: false }))
    this.screen = new THREE.Mesh(new THREE.BufferGeometry())
    this.screen.geometry.setDrawRange(0, 3)
    this.screen.frustumCulled = false
    this.camera = new THREE.Camera()
    const flat = { vertexShader: TRIANGLE, depthTest: false, depthWrite: false }
    this.down = new THREE.ShaderMaterial({ ...flat,
      uniforms: { image: { value: null }, px: { value: new THREE.Vector2() }, first: { value: 0 } },
      fragmentShader: /* glsl */ `
        uniform sampler2D image; uniform vec2 px; uniform float first; varying vec2 vUv;
        vec3 at(float x, float y) {
          vec3 c = min(texture2D(image, vUv + px * vec2(x, y)).rgb, vec3(24.0));
          if (first < 0.5) return c;
          float l = max(c.r, max(c.g, c.b)); // only what's brighter than white (glow_hdr_threshold), eased in
          return c * (smoothstep(0.8, 1.7, l) * 0.97 + 0.03) / (1.0 + l * 0.06);
        }
        void main() {
          vec3 c = at(0.0, 0.0) * 0.125;
          c += (at(-1.0, -1.0) + at(1.0, -1.0) + at(-1.0, 1.0) + at(1.0, 1.0)) * 0.125;
          c += (at(-2.0, 0.0) + at(2.0, 0.0) + at(0.0, -2.0) + at(0.0, 2.0)) * 0.0625;
          c += (at(-2.0, -2.0) + at(2.0, -2.0) + at(-2.0, 2.0) + at(2.0, 2.0)) * 0.03125;
          gl_FragColor = vec4(c, 1.0);
        }` })
    this.up = new THREE.ShaderMaterial({ ...flat, transparent: true, blending: THREE.AdditiveBlending,
      uniforms: { image: { value: null }, px: { value: new THREE.Vector2() }, k: { value: 1 } },
      fragmentShader: /* glsl */ `
        uniform sampler2D image; uniform vec2 px; uniform float k; varying vec2 vUv;
        vec3 at(float x, float y) { return texture2D(image, vUv + px * vec2(x, y)).rgb; }
        void main() {
          vec3 c = at(0.0, 0.0) * 4.0 + (at(-1.0, 0.0) + at(1.0, 0.0) + at(0.0, -1.0) + at(0.0, 1.0)) * 2.0
            + at(-1.0, -1.0) + at(1.0, -1.0) + at(-1.0, 1.0) + at(1.0, 1.0);
          gl_FragColor = vec4(c / 16.0 * k, 1.0);
        }` })
    this.lens = { depths: { value: this.target.depthTexture }, lens: { value: new THREE.Vector4(30, 16, 0, 0) }, clip: { value: new THREE.Vector2() } }
    this.blur = new THREE.ShaderMaterial({ ...flat, uniforms: { ...this.lens, image: { value: this.target.texture }, wide: { value: new THREE.Vector2() } },
      fragmentShader: FOCUS + /* glsl */ `
        uniform sampler2D image; uniform vec2 wide; varying vec2 vUv;
        void main() {
          float s = softness(vUv);
          vec3 sum = texture2D(image, vUv).rgb * 0.02;
          float all = 0.02;
          for (int i = 0; i < 28; i++) {
            float r = sqrt((float(i) + 0.5) / 28.0);
            float a = float(i) * 2.39996;
            vec2 at = vUv + vec2(cos(a), sin(a)) * r * wide * max(s, 0.25);
            float w = softness(at); // (what's in focus doesn't bleed into what isn't)
            sum += min(texture2D(image, at).rgb, vec3(12.0)) * w;
            all += w;
          }
          gl_FragColor = vec4(sum / all, 1.0);
        }` })
    this.last = new THREE.ShaderMaterial({ ...flat,
      uniforms: { ...this.lens, soft: { value: this.soft.texture }, image: { value: this.target.texture }, glow: { value: this.mips[0].texture }, strength: { value: 0.26 },
        rush: { value: 0 }, zoom: { value: 0 }, way: { value: new THREE.Vector2(1, 0) }, middle: { value: new THREE.Vector2(0.5, 0.5) },
        aspect: { value: 1.6 }, time: { value: 0 } },
      fragmentShader: FOCUS + /* glsl */ `
        uniform sampler2D image, glow, soft;
        uniform float strength, rush, zoom, aspect, time;
        uniform vec2 way, middle;
        varying vec2 vUv;
        float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
        vec3 fitted(vec3 v) { return (v * (v + 0.0245786) - 0.000090537) / (v * (0.983729 * v + 0.432951) + 0.238081); }
        vec3 aces(vec3 c) {
          c = c * mat3(0.59719, 0.35458, 0.04823, 0.07600, 0.90834, 0.01566, 0.02840, 0.13383, 0.83777) * 1.8;
          c = fitted(c) * mat3(1.60475, -0.53108, -0.07367, -0.10208, 1.10813, -0.00605, -0.00327, -0.07276, 1.07602);
          return c / fitted(vec3(5.0 * 1.8));
        }
        void main() {
          vec2 from = (vUv - middle) * vec2(aspect, 1.0);
          float edge = smoothstep(0.3, 1.0, length(from)) * rush;
          vec3 c = vec3(0.0);
          if (edge > 0.003) {
            vec2 along = mix(way, normalize(from + 1e-4), zoom);
            vec2 smear = vec2(along.x / aspect, along.y) * edge * (0.05 + 0.07 * zoom);
            float jitter = hash(gl_FragCoord.xy + time) - 0.5;
            for (int i = 0; i < 9; i++) {
              vec2 at = vUv + smear * ((float(i) + jitter) / 8.0 - 0.5);
              c.r += texture2D(image, at + smear * 0.12).r;
              c.g += texture2D(image, at).g;
              c.b += texture2D(image, at - smear * 0.12).b;
            }
            c /= 9.0;
          } else {
            c = texture2D(image, vUv).rgb;
            if (lens.z > 0.0) c = mix(c, texture2D(soft, vUv).rgb, smoothstep(0.0, 0.35, softness(vUv)));
          }
          if (lens.w > 0.0) c *= 1.0 - lens.w * softness(vUv);
          c += texture2D(glow, vUv).rgb * strength * (1.0 - 0.75 * lens.w);
          c *= 1.0 - 0.45 * edge;
          c = clamp(aces(max(c, 0.0)), 0.0, 1.0);
          gl_FragColor = vec4(c, 1.0);
          #include <colorspace_fragment>
          c = gl_FragColor.rgb;
          c = (c - 0.5) * 1.04 + 0.5;
          c = mix(vec3(dot(c, vec3(0.299, 0.587, 0.114))), c, 1.08);
          float corner = length((vUv - 0.5) * vec2(1.0, 0.9));
          c *= 1.0 - 0.5 * smoothstep(0.42, 0.85, corner);
          gl_FragColor.rgb = c + (hash(gl_FragCoord.xy + fract(time) * 61.0) - 0.5) / 255.0; // (no banding in the dark)
        }` })
  }

  setQuality(samples, behind, shadowsEvery) {
    if (this.target.samples !== samples) {
      this.target.samples = samples
      this.target.dispose() // (made again, with that many, at the next frame)
    }
    this.scaleBehind = behind
    this.shadowsEvery = shadowsEvery
  }

  resize(w, h) {
    this.target.setSize(w, h)
    this.behind.setSize(Math.max(1, Math.round(w * this.scaleBehind)), Math.max(1, Math.round(h * this.scaleBehind)))
    // The same few steps down whatever the screen, so the glow is as wide on a phone as on a big one.
    this.mips.forEach((mip, i) => mip.setSize(Math.max(2, w >> (i + 1)), Math.max(2, h >> (i + 1))))
    this.soft.setSize(w >> 1, h >> 1)
    this.blur.uniforms.wide.value.set(0.0058 * h / w, 0.0058)
    this.last.uniforms.aspect.value = w / h
  }

  _draw(material, target) {
    this.screen.material = material
    this.renderer.setRenderTarget(target)
    this.renderer.render(this.screen, this.camera)
  }

  /** `scene` seen by `camera`, on the screen. Layer 1 is what's left out of the picture jelly bends (jelly itself). */
  render(scene, camera, time) {
    const { renderer, mips, down, up, last } = this
    renderer.autoClear = true
    // The shadows are drawn once a frame, or less: with the jelly in them, so not in the first of the two pictures.
    camera.layers.set(0)
    renderer.shadowMap.autoUpdate = !this.frames // (the first time there's no shadow map yet)
    renderer.setRenderTarget(this.behind)
    renderer.render(scene, camera)
    renderer.shadowMap.autoUpdate = this.frames++ % this.shadowsEvery === 0
    camera.layers.enable(1)
    renderer.setRenderTarget(this.target)
    renderer.render(scene, camera)
    renderer.shadowMap.autoUpdate = true
    renderer.autoClear = false
    this.lens.clip.value.set(camera.near, camera.far)
    if (this.lens.lens.value.z > 0) this._draw(this.blur, this.soft)
    let from = this.target
    mips.forEach((mip, i) => {
      down.uniforms.image.value = from.texture
      down.uniforms.px.value.set(1 / from.width, 1 / from.height)
      down.uniforms.first.value = i ? 0 : 1
      this._draw(down, mip)
      from = mip
    })
    for (let i = LEVELS - 1; i > 0; i--) {
      up.uniforms.image.value = mips[i].texture
      up.uniforms.px.value.set(1 / mips[i].width, 1 / mips[i].height)
      up.uniforms.k.value = 0.85
      this._draw(up, mips[i - 1])
    }
    last.uniforms.time.value = time % 100
    this._draw(last, null)
  }
}
