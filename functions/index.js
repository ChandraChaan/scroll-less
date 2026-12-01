// ScrollLess Cloud Functions. sendPush: the owner console sends an announcement to every install
// that turned announcements on, or a test to the owner's own phone. Both go to FCM topics, so no
// device token is ever stored or passed around. Only an admin (custom claim `admin`, or an admins/{uid} record) may call it. Each send is
// recorded in campaigns/{id}. See docs/ADMIN.md.

const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { setGlobalOptions, logger } = require('firebase-functions/v2');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
const { getMessaging } = require('firebase-admin/messaging');
const lib = require('./lib');

initializeApp();
setGlobalOptions({ region: 'asia-south1', maxInstances: 2, memory: '256MiB', timeoutSeconds: 60 });

const db = getFirestore();

async function isAdmin(auth) {
  if (!auth) return false;
  if (auth.token && auth.token.admin === true) return true;
  return (await db.doc(`admins/${auth.uid}`).get()).exists;
}

/** Installs that reported announcements on. A count, never the documents. */
async function reach(audience) {
  if (audience.type === 'test') return 1;
  const snap = await db.collection('installs').where('np', '==', true).count().get();
  return snap.data().count;
}

exports.sendPush = onCall(async (request) => {
  if (!(await isAdmin(request.auth))) throw new HttpsError('permission-denied', 'Only the owner can send announcements.');
  let req;
  try {
    req = lib.parseRequest(request.data);
  } catch (e) {
    if (e instanceof lib.PushError) throw new HttpsError(e.code, e.message);
    throw e;
  }
  const estimate = await reach(req.audience);
  if (req.dryRun) return { reach: estimate };
  if (lib.isBroadcast(req.audience.type) && lib.inQuietHours() && !req.force) {
    throw new HttpsError('failed-precondition', 'Quiet hours (9 PM–6 AM India time): send in the morning, or tick "Send anyway".');
  }

  const ref = db.collection('campaigns').doc();
  await ref.set({
    ...lib.record(req),
    by: request.auth.uid,
    at: FieldValue.serverTimestamp(),
    reach: estimate,
    status: 'sending',
  });
  try {
    await getMessaging().send(lib.message(req, ref.id));
  } catch (e) {
    await ref.update({ status: 'failed', error: `${e.code || e.message}`.slice(0, 200) });
    logger.warn('sendPush failed', ref.id, e.message);
    throw new HttpsError('internal', `Firebase Cloud Messaging refused the message: ${e.code || e.message}`);
  }
  await ref.update({ status: 'sent' });
  logger.info('sendPush', { id: ref.id, audience: req.audience.type, reach: estimate });
  return { id: ref.id, reach: estimate };
});
