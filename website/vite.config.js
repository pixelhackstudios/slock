import { createHash } from 'node:crypto'
import { readdirSync, readFileSync } from 'node:fs'
import { defineConfig } from 'vite'

// The world's files and the film keep their names when they change, and browsers may hold on to old ones for a while
// (GitHub Pages gives them ten minutes). So the page asks for them with a version, made from what's in them: otherwise
// someone who had just visited gets the new page with the old maze, and it can't start.
const files = createHash('sha1')
const here = `${import.meta.dirname}/public`
for (const name of readdirSync(`${here}/world`, { recursive: true }).sort().map((f) => `world/${f}`).concat('media/run.mp4')) {
  if (/\.\w+$/.test(name)) files.update(name).update(readFileSync(`${here}/${name}`))
}

// Served from https://pixelhackstudios.github.io/slock/
export default defineConfig({
  base: '/slock/',
  define: { 'import.meta.env.FILES': JSON.stringify(files.digest('hex').slice(0, 10)) },
  // three.js is most of the script, and it's needed up front.
  build: { target: 'es2022', assetsInlineLimit: 0, chunkSizeWarningLimit: 800 },
})
