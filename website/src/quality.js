// Keeps the page smooth on whatever it's running on: when frames come slowly for a while, the picture gets a notch
// simpler. It never goes back up, so it can't flicker between two.
const SLOW = 23      // milliseconds a frame: under about 45 a second
const WATCH = 45     // frames looked at before deciding
const NOTCHES = [    // sharpness (times the screen's own), smoothing of edges, sharpness of what shows through jelly, shadows every n frames
  { sharp: 1, samples: 4, behind: 0.4, shadows: 1 },
  { sharp: 0.8, samples: 2, behind: 0.25, shadows: 1 },
  { sharp: 0.62, samples: 2, behind: 0.2, shadows: 2 },
  { sharp: 0.48, samples: 0, behind: 0.15, shadows: 3 },
]

export class Quality {
  constructor(world, dpr, notch = 0) {
    this.world = world
    this.dpr = dpr
    this.notch = notch
    this.times = []
    this._set()
  }

  /** `ms`: how long the last frame took. */
  frame(ms) {
    if (ms > 250 || document.hidden) return (this.times.length = 0) // (away, or not being shown)
    this.times.push(ms)
    if (this.times.length < WATCH) return
    const usual = this.times.sort((a, b) => a - b)[WATCH >> 1]
    this.times.length = 0
    if (usual < SLOW || this.notch === NOTCHES.length - 1) return
    this.notch++
    this._set()
  }

  _set() {
    const { sharp, ...rest } = NOTCHES[this.notch]
    this.world.setQuality({ dpr: Math.max(0.6, this.dpr * sharp), ...rest })
  }
}
