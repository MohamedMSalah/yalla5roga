import { createInterface } from 'node:readline';

// Only these immutable historical locations were reviewed. Never exempt verified results.
const reviewed = new Set([
  // Invalid URL fixtures with userinfo.
  'URI:0b6f9cfd55beb9348cc30f17e94084df64838fdc:backend/tests/place-enrichment.test.ts:138',
  'URI:b4a4781aeaaf96563742378cdba7f6a473d22b50:flutter/test/app_config_test.dart:107',
  // Cookie policy anchor in the bundled license notice.
  'Privacy:da785f6d6780ff27a924bc6188c39754c99256bc:backend/licenses/Foursquare-NOTICE.html:281',
  // Placeholder database URL.
  'Postgres:0addf42254cea2b7431937c5775b0001ab98d6fe:.env.example:3',
]);

const status = Number(process.argv[2]);
let accepted = 0;
let blocked = 0;
for await (const record of createInterface({ input: process.stdin })) {
  let result;
  try {
    result = JSON.parse(record);
  } catch {
    // JSON parser errors can contain raw credentials.
    throw new Error('Invalid TruffleHog output');
  }
  const { DetectorName: detector, Verified: verified } = result;
  const { commit, file, line } = result.SourceMetadata.Data.Git;
  if (verified === false && reviewed.has([detector, commit, file, line].join(':'))) {
    accepted++;
    continue;
  }
  console.log(JSON.stringify({ detector, verified, commit, file, line }));
  blocked++;
}
console.log(`TruffleHog: ${accepted} reviewed historical matches, ${blocked} blocking findings`);
// 183 means --fail found results. Preserve scanner errors and fail on missing output.
if (status !== 0 && status !== 183) process.exitCode = status || 1;
else if (blocked || (status === 183 && !accepted)) process.exitCode = 183;
