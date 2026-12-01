#!/usr/bin/env node
// Grants or revokes the ScrollLess admin custom claim. Run by the owner only, on a trusted computer:
//
//   gcloud auth application-default login     # once, as the owner of scroll-less-chandra
//   cd tools/admin && npm install
//   node set-admin-claim.mjs --email you@gmail.com            # grant
//   node set-admin-claim.mjs --email you@gmail.com --revoke   # revoke
//   node set-admin-claim.mjs --email you@gmail.com --show     # print the account's claims, change nothing
//
// The account must have signed in once with Google from the app's owner console first. After a
// grant, tap "Check again" there (the app asks for a fresh token). Fixed to project scroll-less-chandra.
import { initializeApp, applicationDefault } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';

const args = process.argv.slice(2);
const at = args.indexOf('--email');
const email = at < 0 ? undefined : args[at + 1];
const revoke = args.includes('--revoke');
const show = args.includes('--show');
if (!email || email.startsWith('--')) {
  console.error('Usage: node set-admin-claim.mjs --email you@gmail.com [--revoke | --show]');
  process.exit(1);
}
initializeApp({ credential: applicationDefault(), projectId: 'scroll-less-chandra' });
const auth = getAuth();
const user = await auth.getUserByEmail(email);
const claims = { ...(user.customClaims ?? {}) };
if (show) {
  console.log(`${user.uid} ${JSON.stringify(claims)}`);
  process.exit(0);
}
if (revoke) delete claims.admin;
else claims.admin = true;
await auth.setCustomUserClaims(user.uid, claims);
if (revoke) await auth.revokeRefreshTokens(user.uid);
console.log(`${revoke ? 'Revoked' : 'Granted'} admin for ${user.uid}`);
