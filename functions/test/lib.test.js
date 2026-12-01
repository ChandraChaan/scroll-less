const test = require('node:test');
const assert = require('node:assert/strict');
const lib = require('../lib');

const ok = { title: ' Hello ', body: 'A new version is out', audience: { type: 'all' } };

test('parseRequest trims and keeps only what the function uses', () => {
  const r = lib.parseRequest({ ...ok, link: 'https://example.com/a', extra: 1 });
  assert.deepEqual(r, {
    title: 'Hello',
    body: 'A new version is out',
    link: 'https://example.com/a',
    audience: { type: 'all' },
    dryRun: false,
    force: false,
  });
});

test('parseRequest refuses empty, too long and malformed input', () => {
  const bad = (d, re) => assert.throws(() => lib.parseRequest(d), (e) => e instanceof lib.PushError && e.code === 'invalid-argument' && re.test(e.message));
  bad(undefined, /Title is empty/);
  bad({ ...ok, title: '  ' }, /Title is empty/);
  bad({ ...ok, body: '' }, /Message is empty/);
  bad({ ...ok, title: 't'.repeat(81) }, /Title is longer/);
  bad({ ...ok, body: 'b'.repeat(401) }, /Message is longer/);
  bad({ ...ok, link: 'http://example.com' }, /https/);
  bad({ ...ok, link: 'javascript:alert(1)' }, /https/);
  bad({ ...ok, audience: { type: 'everyone' } }, /Unknown audience/);
  bad({ ...ok, audience: undefined }, /Unknown audience/);
});

test('dry run and force are true only when exactly true', () => {
  assert.equal(lib.parseRequest({ ...ok, dryRun: true }).dryRun, true);
  assert.equal(lib.parseRequest({ ...ok, dryRun: 'true' }).dryRun, false);
  assert.equal(lib.parseRequest({ ...ok, force: true }).force, true);
  assert.equal(lib.parseRequest({ ...ok, force: 1 }).force, false);
});

test('quiet hours are 9 PM to 6 AM India time', () => {
  const ist = (h, m = 0) => new Date(Date.UTC(2026, 11, 1, h, m) - 330 * 60000);
  assert.equal(lib.inQuietHours(ist(20, 59)), false);
  assert.equal(lib.inQuietHours(ist(21, 0)), true);
  assert.equal(lib.inQuietHours(ist(0, 30)), true);
  assert.equal(lib.inQuietHours(ist(5, 59)), true);
  assert.equal(lib.inQuietHours(ist(6, 0)), false);
  assert.equal(lib.inQuietHours(ist(12, 0)), false);
});

test('only a test send skips quiet hours', () => {
  assert.equal(lib.isBroadcast('all'), true);
  assert.equal(lib.isBroadcast('test'), false);
});

test('a broadcast goes to the announcements topic, a test to the owner\'s topic', () => {
  const all = lib.message(lib.parseRequest({ ...ok, link: 'https://example.com' }), 'c1');
  assert.equal(all.topic, lib.TOPIC);
  assert.equal(all.token, undefined);
  assert.deepEqual(all.notification, { title: 'Hello', body: 'A new version is out' });
  assert.deepEqual(all.data, { c: 'c1', link: 'https://example.com' });
  assert.equal(all.android.notification.channelId, lib.CHANNEL);

  // Whatever a caller puts in the audience, a test never reaches the announcements topic or a token.
  const one = lib.message(lib.parseRequest({ ...ok, audience: { type: 'test', value: 'announcements', topic: 'announcements' } }), 'c2');
  assert.equal(one.topic, lib.TEST_TOPIC);
  assert.equal(one.token, undefined);
});

test('the campaign record holds the text and the audience type only', () => {
  const rec = lib.record(lib.parseRequest({ ...ok, audience: { type: 'test' }, dryRun: true }));
  assert.deepEqual(rec, { title: 'Hello', body: 'A new version is out', link: '', audience: 'test' });
});
