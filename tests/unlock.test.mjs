import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

const source = readFileSync(new URL('../plugins/seaglass.unlock/unlock.js', import.meta.url), 'utf8').replace('.pragma library', '')
const windowsOn = new Function(source + '\nreturn windowsOn')()
const monitor = { id: 0, x: 1920, y: 0, workspaceId: 3 }
const client = (address, more) => ({ address: '0x' + address, at: [1920, 26], size: [800, 600], mapped: true, hidden: false, floating: false, pinned: false, fullscreen: 0, focusHistoryID: 0, monitor: 0, workspace: { id: 3 }, ...more })

test('only the windows of the workspace on this monitor, in its coordinates', () => {
  const found = windowsOn([client('a'), client('b', { workspace: { id: 4 } }), client('c', { hidden: true }), client('d', { mapped: false }), {}, undefined], monitor)
  assert.deepEqual(found.map(w => [w.address, w.x, w.y]), [['a', 0, 26]])
})
test('pinned windows show on every workspace of their monitor', () => {
  const pinned = { pinned: true, workspace: { id: 9 } }
  assert.deepEqual(windowsOn([client('a', pinned), client('b', { ...pinned, monitor: 1 })], monitor).map(w => w.address), ['a'])
})
test('floating windows lie on top, the last used above the rest', () => {
  const order = windowsOn([client('f1', { floating: true, focusHistoryID: 1 }), client('f2', { floating: true, focusHistoryID: 2 }), client('t', { focusHistoryID: 0 })], monitor)
  assert.deepEqual(order.map(w => w.address), ['t', 'f2', 'f1'])
})
test('no monitor, no windows', () => assert.deepEqual(windowsOn([client('a')], null), []))
