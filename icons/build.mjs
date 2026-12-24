#!/usr/bin/env node
// Draws the Sea Glass app icons: node icons/build.mjs
//
// Every icon is flat shapes stacked on each other. The depth comes from the same
// three things everywhere: a gradient lit from the top right, a thin off-white
// rim on that side, and a soft shadow to the bottom left. So a new app only
// needs its shapes and colors; add it to `icons` below, once per style.
//
// Only paths and linear gradients are used. Omarchy's shell draws icons with Qt,
// which leaves out or approximates SVG filters, masks and clip paths.
import fs from 'node:fs'
import path from 'node:path'

const here = import.meta.dirname
let defs

// ---------------------------------------------------------------- shapes --
const roundRect = ([x, y, w, h], r) =>
  `M${x + r} ${y}H${x + w - r}A${r} ${r} 0 0 1 ${x + w} ${y + r}V${y + h - r}A${r} ${r} 0 0 1 ${x + w - r} ${y + h}` +
  `H${x + r}A${r} ${r} 0 0 1 ${x} ${y + h - r}V${y + r}A${r} ${r} 0 0 1 ${x + r} ${y}Z`
const shrink = ([x, y, w, h], by) => [x + by, y + by, w - 2 * by, h - 2 * by]
const circle = r => `M${256 - r} 256A${r} ${r} 0 1 1 ${256 + r} 256A${r} ${r} 0 1 1 ${256 - r} 256Z`
const scaled = (factor, centerY, body) =>
  `<g transform="translate(256 256) scale(${factor}) translate(-256 -${centerY})">${body}</g>`

// ----------------------------------------------------------------- light --
const SHADOW = '#04161c'
const LIGHT = '#fffdf6'
const gradient = (stops, x1, y1, x2, y2) => {
  const id = `g${defs.length + 1}`
  defs.push(`<linearGradient id="${id}" gradientUnits="userSpaceOnUse" x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}">` +
    stops.map(([at, color, alpha = 1]) =>
      `<stop offset="${at}" stop-color="${color}"${alpha < 1 ? ` stop-opacity="${+alpha.toFixed(3)}"` : ''}/>`).join('') +
    '</linearGradient>')
  return `url(#${id})`
}
const lit = ([light, dark], [x, y, w, h]) => gradient([[0, light], [1, dark]], x + w * .8, y, x + w * .2, y + h)
const shadow = (d, strength = 1) =>
  `<g transform="translate(-5 11)" fill="${SHADOW}" stroke="${SHADOW}" stroke-linejoin="round">` +
  [[26, .05], [16, .07], [7, .1], [0, .16]].map(([width, alpha]) =>
    `<path d="${d}" stroke-width="${width}" opacity="${+(alpha * strength).toFixed(3)}"/>`).join('') + '</g>'
const plane = (d, colors, box, strength) => shadow(d, strength) + `<path d="${d}" fill="${lit(colors, box)}"/>`
const rim = (d, [x, y, w, h], alpha, width = 6) => `<path d="${d}" fill="none" stroke="${gradient(
  [[0, LIGHT, alpha], [.45, LIGHT, alpha * .18], [1, LIGHT, 0]], x + w, y, x + w * .25, y + h)}" stroke-width="${width}"/>`

// ----------------------------------------------------------------- parts --
const TILE = [36, 36, 440, 440]
const tile = (colors, body) =>
  plane(roundRect(TILE, 104), colors, TILE) + rim(roundRect(shrink(TILE, 4), 100), TILE, .7, 8) + body
const glassTile = body =>
  shadow(roundRect(TILE, 104), .8) +
  `<path d="${roundRect(TILE, 104)}" fill="${gradient([[0, '#f6faf8', .42], [1, '#aebfc0', .2]], 400, 36, 110, 476)}"/>` +
  rim(roundRect(shrink(TILE, 4), 100), TILE, .85, 8) + body

const folder = ({ back, paper, front }) => {
  const sheet = [104, 172, 304, 190], cover = [48, 226, 416, 196]
  return plane('M60 142Q60 100 102 100H182Q204 100 218 116L232 132Q238 138 248 138H410Q452 138 452 180V360Q452 402 410 402H102Q60 402 60 360Z',
    back, [60, 100, 392, 300]) +
    plane(roundRect(sheet, 24), paper, sheet) +
    plane(roundRect(cover, 44), front, cover) + rim(roundRect(shrink(cover, 3), 41), cover, .9)
}
const globe = ({ sphere, middle, near, lines, alpha }) => {
  const box = [62, 62, 388, 388]
  const segment = (rx, colors) => `<ellipse cx="256" cy="256" rx="${rx}" ry="194" fill="${lit(colors, [256 - rx, 62, 2 * rx, 388])}"/>`
  return plane(circle(194), sphere, box) +
    `<g transform="rotate(18 256 256)">${segment(130, middle)}${segment(52, near)}` +
    `<path d="M87 160Q256 192 425 160M62 256Q256 296 450 256M87 352Q256 392 425 352" fill="none" stroke="${lines}" stroke-width="12" opacity="${alpha}"/></g>` +
    rim(circle(191), box, .9)
}
const prompt = ({ chevron, cursor }) => {
  const line = (d, colors, box) =>
    `<g transform="translate(-6 11)" fill="none" stroke="${SHADOW}" stroke-linecap="round" stroke-linejoin="round">` +
    `<path d="${d}" stroke-width="60" opacity=".12"/><path d="${d}" stroke-width="46" opacity=".28"/></g>` +
    `<path d="${d}" fill="none" stroke="${lit(colors, box)}" stroke-width="44" stroke-linecap="round" stroke-linejoin="round"/>`
  return line('M150 178L236 256L150 334', chevron, [128, 156, 130, 200]) + line('M286 336H366', cursor, [264, 314, 124, 44])
}
const screen = (colors, body) => {
  const box = [48, 82, 416, 348]
  return plane(roundRect(box, 60), colors, box) + rim(roundRect(shrink(box, 3), 57), box, .6) + body
}

// ----------------------------------------------------------------- icons --
const WHITE = ['#ffffff', '#cfdedd'], SLATE = ['#56646a', '#141b1e']
const icons = {
  // A colored tile per app with an off-white symbol on it.
  tile: {
    files: () => tile(['#8cc6df', '#2a6a90'], scaled(.7, 261, folder({
      back: ['#c4e1ec', '#8dbdd2'], paper: ['#ffffff', '#e8ecea'], front: ['#fbfaf5', '#cfe0e6'] }))),
    browser: () => tile(['#9fdcc6', '#24776a'], scaled(.78, 256, globe({
      sphere: ['#cfeadd', '#86bfae'], middle: ['#e6f4ec', '#aad5c6'], near: ['#fffef9', '#d9ece4'], lines: '#24776a', alpha: .5 }))),
    terminal: () => tile(SLATE, prompt({ chevron: WHITE, cursor: ['#a8ecdc', '#4fb09d'] })),
  },
  // The object itself, without a tile.
  loose: {
    files: () => folder({ back: ['#5fa3c4', '#235a7c'], paper: ['#ffffff', '#dde5e4'], front: ['#a6d7ea', '#3c86ab'] }),
    browser: () => globe({ sphere: ['#5fb39d', '#1c6258'], middle: ['#8fd3bd', '#2f8a79'], near: ['#c9eedf', '#5bb39d'], lines: '#114a43', alpha: .42 }),
    terminal: () => screen(SLATE, prompt({ chevron: ['#c2f3e6', '#58b9a6'], cursor: WHITE })),
  },
  // A see-through tile; the wallpaper gives the color.
  glass: {
    files: () => glassTile(scaled(.7, 261, folder({
      back: ['#a9bcbe', '#7d9295'], paper: ['#dfe7e6', '#b9c8c8'], front: ['#ffffff', '#d3dddb'] }))),
    browser: () => glassTile(scaled(.78, 256, globe({
      sphere: ['#b4c5c6', '#7d9295'], middle: ['#dbe4e3', '#a9babb'], near: ['#ffffff', '#d6dfdd'], lines: '#4a6064', alpha: .5 }))),
    terminal: () => glassTile(prompt({ chevron: ['#ffffff', '#d6dfdd'], cursor: ['#dfe7e6', '#a9babb'] })),
  },
}

for (const [style, set] of Object.entries(icons)) {
  fs.mkdirSync(path.join(here, style), { recursive: true })
  for (const [name, draw] of Object.entries(set)) {
    defs = []
    const body = draw()
    fs.writeFileSync(path.join(here, style, `${name}.svg`),
      `<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">\n<defs>\n${defs.join('\n')}\n</defs>\n${body}\n</svg>\n`)
  }
}
