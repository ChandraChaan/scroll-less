// Pure helpers for sendPush (index.js): validation, quiet hours and the FCM message. No Firebase
// calls, so test/lib.test.js runs them with plain `node --test`.

/** Every install that turned announcements on subscribes to this topic; no device tokens are stored. */
const TOPIC = 'announcements';
/** The owner's own phone subscribes to this one from the console, for test sends. */
const TEST_TOPIC = 'owner-test';
const AUDIENCES = ['all', 'test'];
const CHANNEL = 'announcements';

/** A request error the callable turns into an HttpsError with this code. */
class PushError extends Error {
  constructor(code, message) {
    super(message);
    this.code = code;
  }
}

function text(raw, max, what, required) {
  const v = `${raw ?? ''}`.trim();
  if (required && !v) throw new PushError('invalid-argument', `${what} is empty`);
  if (v.length > max) throw new PushError('invalid-argument', `${what} is longer than ${max}`);
  return v;
}

/** Checks and normalises what the console sent. */
function parseRequest(data) {
  const d = data || {};
  const title = text(d.title, 80, 'Title', true);
  const body = text(d.body, 400, 'Message', true);
  const link = `${d.link ?? ''}`.trim();
  if (link && !/^https:\/\/[^\s]{1,300}$/.test(link)) throw new PushError('invalid-argument', 'The link must be https://…');
  const a = d.audience || {};
  const type = `${a.type ?? ''}`;
  if (!AUDIENCES.includes(type)) throw new PushError('invalid-argument', `Unknown audience ${type}`);
  return {
    title,
    body,
    link,
    audience: { type },
    dryRun: d.dryRun === true,
    force: d.force === true,
  };
}

/** Broadcasts wait for the morning: 9 PM to 6 AM India time is quiet. */
function inQuietHours(now = new Date()) {
  const minutes = (now.getUTCHours() * 60 + now.getUTCMinutes() + 330) % 1440; // IST is UTC+5:30
  const hour = Math.floor(minutes / 60);
  return hour >= 21 || hour < 6;
}

const isBroadcast = (type) => type !== 'test';

/** One FCM HTTP v1 message, to the announcements topic or to the owner's test topic. */
function message(req, campaign) {
  return {
    topic: req.audience.type === 'test' ? TEST_TOPIC : TOPIC,
    notification: { title: req.title, body: req.body },
    data: { c: campaign, link: req.link },
    android: { priority: 'normal', notification: { channelId: CHANNEL, icon: 'ic_notification' } },
  };
}

/** What is kept in campaigns/{id}. */
function record(req) {
  return { title: req.title, body: req.body, link: req.link, audience: req.audience.type };
}

module.exports = { TOPIC, TEST_TOPIC, CHANNEL, PushError, parseRequest, inQuietHours, isBroadcast, message, record };
