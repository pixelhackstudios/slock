// The film of a run: it grows until it fills the screen as you scroll through its chapter, plays only while it's on
// screen, and has its own sound and pause buttons.
export function setupFilm(chapter, reduced) {
  const video = chapter.querySelector('video')
  const reel = chapter.querySelector('.reel')
  const sound = chapter.querySelector('.reel-sound')
  const pause = chapter.querySelector('.reel-pause')
  let stopped = reduced // by hand (or by asking for less motion)
  let near = false

  const play = () => {
    if (!video.src) video.src = `${import.meta.env.BASE_URL}${video.dataset.src}?v=${import.meta.env.FILES}`
    video.play().catch(() => {})
  }
  new IntersectionObserver(([e]) => {
    near = e.isIntersecting
    if (near && !stopped) play()
    else video.pause()
    if (!near) video.muted = true
  }, { threshold: 0.35 }).observe(reel)

  sound.addEventListener('click', () => {
    video.muted = !video.muted
    if (!video.muted) {
      stopped = false
      play()
    }
  })
  pause.addEventListener('click', () => {
    stopped = !video.paused
    if (stopped) video.pause()
    else play()
  })
  const tell = () => {
    sound.textContent = video.muted ? 'Sound on' : 'Sound off'
    sound.setAttribute('aria-pressed', String(!video.muted))
    pause.setAttribute('aria-label', video.paused ? 'Play the film' : 'Pause the film')
    chapter.classList.toggle('playing', !video.paused)
  }
  for (const type of ['volumechange', 'play', 'pause']) video.addEventListener(type, tell)
  tell()

  return {
    /** Grow with the scroll. True when there's nothing but film on the screen. */
    update() {
      const r = chapter.getBoundingClientRect()
      if (r.top > innerHeight || r.bottom < 0) return false
      const t = Math.min(1, Math.max(0, -r.top / Math.max(1, (r.height - innerHeight) * 0.72)))
      reel.style.setProperty('--grow', (t * t * (3 - 2 * t)).toFixed(4))
      const v = video.getBoundingClientRect()
      const { clientWidth, clientHeight } = document.documentElement // (without the scroll bar)
      return t >= 1 && v.top <= 0.5 && v.left <= 0.5 && v.right >= clientWidth - 0.5 && v.bottom >= clientHeight - 0.5
    },
  }
}
