// Run after building examples/browser for the JS release target.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const root = new URL('../', import.meta.url);
const read = path => readFileSync(new URL(path, root), 'utf8').replaceAll('\r\n', '\n');
const fixture = file => read('examples/quickstart/' + file);
const args = fixture('request.txt').trim().split(/\s+/);
const expected = fixture('expected_output.txt');
const data = fixture('points.csv');

const js = read('_build/js/release/build/examples/browser/browser.js');
const {runDemo} = await import('data:text/javascript;base64,' + Buffer.from(js).toString('base64'));
const solve = (argv, text = data) => runDemo(argv.join('\n'), text).replace(/\n*$/, '\n');
assert.equal(solve(args), expected);
assert.equal(solve(args, data.replaceAll('\n', '\r\n')), expected);
assert.match(solve(args, 'invalid'), /^error:/);
console.log('PASS  JS entry point, CRLF input and malformed data');

const nearest = argv => JSON.parse(solve([...argv, '--json'])).queries[0].neighbors;
const hits = nearest(args);
assert.deepEqual(hits.map(x => x.label), ['Library', 'Depot', 'Market']);
assert.deepEqual(hits.map(x => x.distance), [1, 3, 3]);
const moved = nearest(args.map(x => x === '2,1' ? '6,1' : x));
assert.equal(moved[0].label, 'Museum');
assert.equal(moved[0].distance, 0);
const euclidean = nearest(args.map(x => x === 'l1' ? 'l2' : x));
assert.ok(Math.abs(euclidean[1].distance - Math.sqrt(5)) < 1e-12);
console.log('PASS  stable ties, zero distance and metric change');
