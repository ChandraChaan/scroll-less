// Firestore security rules, run against the local emulator:
//
//   firebase emulators:exec --only firestore --project demo-scroll-less "npm --prefix functions run test:rules"
//
// (needs Java 21+). Nothing here touches the real project.
const test = require('node:test');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const { initializeTestEnvironment, assertFails, assertSucceeds } = require('@firebase/rules-unit-testing');
const { doc, getDoc, setDoc, updateDoc, deleteDoc, addDoc, collection, getDocs, query, where, serverTimestamp } = require('firebase/firestore');

let env;
const install = () => ({ firstSeen: serverTimestamp(), lastSeen: serverTimestamp(), v: '1.3.0', build: 6, lang: 'en', np: false });
const note = (uid) => ({ uid, at: serverTimestamp(), kind: 'idea', text: 'A weekly summary would help', v: '1.3.0', build: 6, lang: 'en', done: false });
const config = () => ({ minBuild: 5, latestBuild: 6, updated: serverTimestamp() });

test.before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-scroll-less',
    firestore: { rules: readFileSync(join(__dirname, '..', '..', 'firestore.rules'), 'utf8') },
  });
});
test.after(() => env.cleanup());
test.beforeEach(() => env.clearFirestore());

const anon = (uid = 'a1') => env.authenticatedContext(uid, { firebase: { sign_in_provider: 'anonymous' } }).firestore();
const google = (uid = 'g1') => env.authenticatedContext(uid, { email: 'someone@example.com' }).firestore();
const claimAdmin = () => env.authenticatedContext('owner', { admin: true }).firestore();
const listedAdmin = () => env.authenticatedContext('listed').firestore();
const nobody = () => env.unauthenticatedContext().firestore();
const seed = (fn) => env.withSecurityRulesDisabled((ctx) => fn(ctx.firestore()));

test('an install writes its own record and nobody else\'s', async () => {
  await assertSucceeds(setDoc(doc(anon('a1'), 'installs/a1'), install()));
  await assertSucceeds(getDoc(doc(anon('a1'), 'installs/a1')));
  await assertFails(setDoc(doc(anon('a1'), 'installs/a2'), install()));
  await assertFails(getDoc(doc(anon('a2'), 'installs/a1')));
  await assertFails(setDoc(doc(nobody(), 'installs/a1'), install()));
});

test('an install record takes only the disclosed fields', async () => {
  const db = anon('a1');
  // Anything about which apps are used, or for how long, is refused outright.
  for (const extra of [{ reels: 40 }, { minutes: 90 }, { apps: ['com.instagram.android'] }, { dev: 'Pixel 7' }, { t: 'push-token' }, { email: 'a@b.c' }]) {
    await assertFails(setDoc(doc(db, 'installs/a1'), { ...install(), ...extra }));
  }
  await assertFails(setDoc(doc(db, 'installs/a1'), { ...install(), v: 'x'.repeat(17) }));
  await assertFails(setDoc(doc(db, 'installs/a1'), { ...install(), build: '6' }));
  await assertFails(setDoc(doc(db, 'installs/a1'), { ...install(), lang: 'x'.repeat(9) }));
  await assertFails(setDoc(doc(db, 'installs/a1'), { ...install(), np: 'yes' }));
  await assertFails(setDoc(doc(db, 'installs/a1'), { ...install(), lastSeen: new Date(2020, 0, 1) }));
  await assertFails(setDoc(doc(db, 'installs/a1'), { ...install(), firstSeen: new Date(2020, 0, 1) }));
  await assertSucceeds(setDoc(doc(db, 'installs/a1'), { firstSeen: serverTimestamp(), lastSeen: serverTimestamp() }));
});

test('firstSeen is fixed after the first write', async () => {
  const db = anon('a1');
  await setDoc(doc(db, 'installs/a1'), install());
  await assertSucceeds(updateDoc(doc(db, 'installs/a1'), { lastSeen: serverTimestamp(), v: '1.3.1', build: 7 }));
  await assertFails(updateDoc(doc(db, 'installs/a1'), { lastSeen: serverTimestamp(), firstSeen: serverTimestamp() }));
  await assertFails(updateDoc(doc(db, 'installs/a1'), { v: '1.3.2' })); // lastSeen must be now
  await assertSucceeds(deleteDoc(doc(db, 'installs/a1')));
});

test('only an admin reads across installs', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'installs/a1'), { v: '1.3.0' });
    await setDoc(doc(db, 'installs/a2'), { v: '1.2.0' });
    await setDoc(doc(db, 'admins/listed'), { since: 1 });
  });
  await assertFails(getDocs(collection(anon('a1'), 'installs')));
  await assertFails(getDocs(collection(google('g1'), 'installs')));
  await assertFails(getDocs(collection(nobody(), 'installs')));
  await assertSucceeds(getDocs(collection(claimAdmin(), 'installs')));
  await assertSucceeds(getDocs(collection(listedAdmin(), 'installs')));
  await assertSucceeds(deleteDoc(doc(claimAdmin(), 'installs/a2')));
  await assertFails(setDoc(doc(claimAdmin(), 'installs/a2'), install())); // not even an admin writes one for somebody else
});

test('nobody can make themselves an admin', async () => {
  await seed((db) => setDoc(doc(db, 'admins/listed'), { since: 1 }));
  await assertFails(setDoc(doc(google('g1'), 'admins/g1'), { since: 1 }));
  await assertFails(setDoc(doc(anon('a1'), 'admins/a1'), { since: 1 }));
  await assertFails(setDoc(doc(claimAdmin(), 'admins/friend'), { since: 1 }));
  await assertFails(deleteDoc(doc(listedAdmin(), 'admins/listed')));
  await assertSucceeds(getDoc(doc(listedAdmin(), 'admins/listed')));
  await assertFails(getDoc(doc(google('g1'), 'admins/listed')));
  await assertSucceeds(getDoc(doc(google('g1'), 'admins/g1'))); // own (missing) record: the app's gate reads it
});

test('feedback: anyone signed in sends, only the sender and the owner see it', async () => {
  const db = anon('a1');
  const ref = await assertSucceeds(addDoc(collection(db, 'feedback'), note('a1')));
  await assertFails(addDoc(collection(db, 'feedback'), note('a2')));
  await assertFails(addDoc(collection(nobody(), 'feedback'), note('a1')));
  await assertFails(addDoc(collection(db, 'feedback'), { ...note('a1'), text: '' }));
  await assertFails(addDoc(collection(db, 'feedback'), { ...note('a1'), text: 'x'.repeat(2001) }));
  await assertFails(addDoc(collection(db, 'feedback'), { ...note('a1'), kind: 'spam' }));
  await assertFails(addDoc(collection(db, 'feedback'), { ...note('a1'), done: true }));
  await assertFails(addDoc(collection(db, 'feedback'), { ...note('a1'), status: 'fixed' }));
  await assertFails(addDoc(collection(db, 'feedback'), { ...note('a1'), at: new Date(2020, 0, 1) }));

  await assertFails(getDocs(collection(db, 'feedback')));
  await assertSucceeds(getDocs(query(collection(db, 'feedback'), where('uid', '==', 'a1'))));
  await assertFails(getDocs(query(collection(anon('a2'), 'feedback'), where('uid', '==', 'a1'))));
  await assertFails(updateDoc(doc(db, ref.path), { done: true }));
  await assertFails(deleteDoc(doc(anon('a2'), ref.path)));

  const owner = claimAdmin();
  await assertSucceeds(getDocs(collection(owner, 'feedback')));
  await assertSucceeds(updateDoc(doc(owner, ref.path), { done: true, status: 'fixed', note: 'In 1.3.1' }));
  await assertFails(updateDoc(doc(owner, ref.path), { text: 'rewritten' }));
  await assertFails(updateDoc(doc(owner, ref.path), { status: 'whatever' }));
  await assertSucceeds(deleteDoc(doc(db, ref.path))); // the sender removes their own
});

test('remote settings: everyone reads, only an admin writes, only in shape', async () => {
  const owner = claimAdmin();
  const ref = (db) => doc(db, 'config/app');
  await assertFails(setDoc(ref(anon('a1')), config()));
  await assertFails(setDoc(ref(google('g1')), config()));
  await assertFails(setDoc(ref(nobody()), config()));
  await assertSucceeds(setDoc(ref(owner), config()));
  await assertSucceeds(getDoc(ref(nobody())));
  await assertSucceeds(getDoc(ref(anon('a1'))));

  await assertFails(setDoc(ref(owner), { ...config(), minBuild: 7 })); // above latestBuild: would lock out the newest build
  await assertFails(setDoc(ref(owner), { ...config(), minBuild: -1 }));
  await assertFails(setDoc(ref(owner), { ...config(), minBuild: '5' }));
  await assertFails(setDoc(ref(owner), { ...config(), updated: new Date(2020, 0, 1) }));
  await assertFails(setDoc(ref(owner), { ...config(), script: 'x' }));
  await assertFails(setDoc(doc(owner, 'config/other'), config()));
  await assertFails(deleteDoc(ref(owner)));

  const notice = { id: 'n1', title: 'Instagram changed', body: 'Update to keep counting Reels.' };
  await assertSucceeds(setDoc(ref(owner), { ...config(), notice }));
  await assertSucceeds(setDoc(ref(owner), { ...config(), notice: { ...notice, link: 'https://example.com/x' } }));
  await assertFails(setDoc(ref(owner), { ...config(), notice: { ...notice, link: 'http://example.com' } }));
  await assertFails(setDoc(ref(owner), { ...config(), notice: { ...notice, title: '' } }));
  await assertFails(setDoc(ref(owner), { ...config(), notice: { ...notice, body: 'x'.repeat(401) } }));
  await assertFails(setDoc(ref(owner), { ...config(), notice: { ...notice, html: '<b>' } }));
  await assertFails(setDoc(ref(owner), { ...config(), notice: 'hello' }));
});

test('campaigns are written by the function only, and everything else is closed', async () => {
  await seed((db) => setDoc(doc(db, 'campaigns/c1'), { title: 'Hi' }));
  await assertSucceeds(getDoc(doc(claimAdmin(), 'campaigns/c1')));
  await assertFails(getDoc(doc(anon('a1'), 'campaigns/c1')));
  await assertFails(setDoc(doc(claimAdmin(), 'campaigns/c2'), { title: 'Hi' }));
  await assertFails(updateDoc(doc(anon('a1'), 'campaigns/c1'), { opens: 1 }));
  await assertFails(getDoc(doc(claimAdmin(), 'usage/a1')));
  await assertFails(setDoc(doc(anon('a1'), 'usage/a1'), { reels: 40 }));
});
