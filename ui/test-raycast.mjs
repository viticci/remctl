// The Raycast extension has no test runner of its own, so its reads are checked here with
// the same bundler. @raycast/api and the remctl process are stand-ins.
import {build} from 'esbuild';
import assert from 'node:assert/strict';
const stubs = {
  '@raycast/api': 'export class Cache { get(){} set(){} } export const Action={Style:{}}, launchCommand=async()=>{}, LaunchType={Background:"background"}, getPreferenceValues=()=>({});',
  react: 'export const useCallback=0, useEffect=0, useRef=0, useState=0;',
  remctl: 'export const errorFrom=()=>new Error(), runRemctl=async()=>({}), workspace=(request)=>globalThis.workspace(request); export class RemctlError extends Error {}',
};
const stub = {name: 'stub', setup(b) {
  b.onResolve({filter: /^(@raycast\/api|react)$|\/remctl$/}, ({path}) => ({path: path.split('/').pop() === 'remctl' ? 'remctl' : path, namespace: 'stub'}));
  b.onLoad({filter: /.*/, namespace: 'stub'}, ({path}) => ({contents: stubs[path]}));
}};
const bundle = await build({entryPoints: [new URL('../raycast/src/tools/get-reminders.ts', import.meta.url).pathname], bundle: true, write: false, format: 'esm', platform: 'node', plugins: [stub]});
const {default: getReminders} = await import('data:text/javascript;base64,' + Buffer.from(bundle.outputFiles[0].text).toString('base64'));

// A library whose only flagged reminder comes last, answered a page at a time like RemCTL does.
const requests = [];
const library = (size) => async ({limit, offset = 0, ...request}) => {
  requests.push({limit, offset, ...request});
  const items = Array.from({length: Math.max(0, Math.min(limit, size - offset))}, (_, i) => ({id: offset + i + 1, title: 'Demo', flagged: offset + i + 1 === size, tags: []}));
  const next = offset + items.length;
  return {items, total: size, nextOffset: next < size ? next : null, lists: [], sections: [], smartLists: [], counts: {}};
};
for (const [size, pages] of [[10_000, 20], [10_001, 21]]) {
  requests.length = 0;
  globalThis.workspace = library(size);
  const answer = await getReminders({view: 'flagged'});
  assert.deepEqual([answer.count, answer.reminders[0]?.id], [1, size], `the flagged reminder at position ${size}`);
  assert.equal(requests.length, pages);
}
// A page that doesn't advance is an error, never a silent partial library or an endless loop.
globalThis.workspace = async () => ({...await library(600)({limit: 500}), nextOffset: 0});
await assert.rejects(getReminders({view: 'flagged'}), /same page/);

requests.length = 0;
globalThis.workspace = library(3);
await getReminders({view: 'completed'});
assert.equal(requests.at(-1).sort, 'completed', 'the newest completions must be on the page Raycast reads');
console.log('Raycast reads passed: every page of a large library, and the newest completions first.');
