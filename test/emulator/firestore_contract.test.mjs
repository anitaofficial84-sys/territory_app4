import assert from 'node:assert/strict';
import fs from 'node:fs';
import { initializeTestEnvironment, assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc, deleteDoc, runTransaction } from 'firebase/firestore';

const projectId = 'territory-emulator-test';
const rules = fs.readFileSync('test/emulator/firestore.rules', 'utf8');
const env = await initializeTestEnvironment({ projectId, firestore: { rules } });

try {
  const userA = env.authenticatedContext('territory-user-a').firestore();
  const userB = env.authenticatedContext('territory-user-b').firestore();
  const signedOut = env.unauthenticatedContext().firestore();
  const aActivity = doc(userA, 'users/territory-user-a/activities/a1');
  const aProgress = doc(userA, 'users/territory-user-a/state/progress');

  await assertSucceeds(setDoc(aActivity, { id: 'a1', distance_km: 2.4 }));
  await assertSucceeds(setDoc(aProgress, { cells: ['a'], coins: 10, xp: 20, carry_m: 30 }));

  await assertFails(getDoc(doc(userB, 'users/territory-user-a/activities/a1')));
  await assertFails(setDoc(doc(userB, 'users/territory-user-a/activities/injected'), { id: 'injected' }));
  await assertFails(getDoc(doc(signedOut, 'users/territory-user-a/state/progress')));

  // A failed/unauthorized cloud cleanup must leave the owner's data intact.
  await assertFails(deleteDoc(doc(userB, 'users/territory-user-a/activities/a1')));
  assert.equal((await assertSucceeds(getDoc(aActivity))).exists(), true);

  // Transactional merge contract: concurrent account-owned updates preserve
  // the union of cells and monotonic counters.
  await assertSucceeds(runTransaction(userA, async (tx) => {
    const snap = await tx.get(aProgress);
    const data = snap.data();
    tx.set(aProgress, {
      cells: [...new Set([...(data.cells ?? []), 'b'])],
      coins: Math.max(data.coins ?? 0, 15),
      xp: Math.max(data.xp ?? 0, 18),
      carry_m: Math.max(data.carry_m ?? 0, 35),
    });
  }));
  const merged = (await assertSucceeds(getDoc(aProgress))).data();
  assert.deepEqual(new Set(merged.cells), new Set(['a', 'b']));
  assert.equal(merged.coins, 15);
  assert.equal(merged.xp, 20);
  assert.equal(merged.carry_m, 35);

  console.log('PASS: owner isolation, signed-out denial, failed-delete preservation, and transactional merge contract');
} finally {
  await env.cleanup();
}
