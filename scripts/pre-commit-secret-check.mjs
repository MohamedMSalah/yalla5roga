import { execFileSync } from 'node:child_process';

const FORBIDDEN_PATH_PATTERNS = [
  /(^|\/)\.env($|\.(?!example$))/i,
  /(^|\/)(google-services\.json|GoogleService-Info\.plist|key\.properties)$/i,
  /\.(pem|key|ppk|p8|p12|pfx|jks|keystore|pgpass|apk|aab|apks|ipa|dump|age)$/i,
  /(^|\/)(firebase-adminsdk|serviceAccount|service-account).*\.json$/i,
  /(^|\/)(id_rsa|id_ed25519|id_ecdsa|oci_api_key)/i,
  /(^|\/)(\.agents|\.agent|\.claude|\.codex|\.cursor|\.gemini|\.antigravity|\.opencode|graphify-out|deploy|database-backups|\.database-backups)\//i,
];

const SECRET_RULES = [
  ['private-key-header', /-----BEGIN (?:RSA |DSA |EC |OPENSSH |ENCRYPTED |PGP )?PRIVATE KEY-----/],
  ['oci-ocid', /ocid1\.[a-z0-9_]+\.[a-z0-9_]*\.[a-z0-9_-]*\.[a-z0-9]{20,}/],
  ['aws-access-key', /\b(?:AKIA|ASIA|ABIA|ACCA)[0-9A-Z]{16}\b/],
  ['google-api-key', /\bAIza[0-9A-Za-z\-_]{35}\b/],
  ['google-oauth-secret', /\bGOCSPX-[A-Za-z0-9_-]{20,}\b/],
  ['gcp-service-account', /"type"\s*:\s*"service_account"/],
  ['github-token', /\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{30,}\b|\bgithub_pat_[A-Za-z0-9_]{30,}\b/],
  ['openai-key', /\bsk-(?:proj-)?[A-Za-z0-9_-]{20,}\b/],
  ['stripe-live-key', /\b(?:sk|rk)_live_[0-9A-Za-z]{20,}\b/],
  ['slack-token', /\bxox[baprs]-[0-9A-Za-z-]{10,}\b/],
  ['sendgrid-key', /\bSG\.[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{20,}\b/],
  ['meta-whatsapp-token', /\bEAA[A-Za-z0-9]{40,}\b/],
  ['sentry-auth-token', /\bsntrys_[A-Za-z0-9_-]{30,}\b/],
  ['neon-real-host', /ep-[a-z0-9-]+(?:\.pooler)?\.[a-z0-9-]+\.aws\.neon\.tech/],
  ['postgres-creds', /postgres(?:ql)?:\/\/[^/\s:@'"`<>]+:(?!PASSWORD@|pass@|fixture@|localhost)[^/\s@'"`<>]{4,}@(?!127\.0\.0\.1|localhost|db\.neon\.tech)/i],
];

const staged = execFileSync('git', ['diff', '--cached', '--name-only', '--diff-filter=ACMR', '-z'], {
  encoding: 'utf8',
}).split('\0').filter(Boolean);

let failed = false;

for (const file of staged) {
  if (FORBIDDEN_PATH_PATTERNS.some((rx) => rx.test(file))) {
    console.error(`[security] Blocked staged path: ${file}`);
    failed = true;
  }
}

if (staged.length > 0) {
  const diff = execFileSync('git', ['diff', '--cached', '-U0', '--no-color', '--', ...staged], {
    encoding: 'utf8',
    maxBuffer: 16 * 1024 * 1024,
  });
  let currentFile = '(unknown)';
  for (const line of diff.split(/\r?\n/)) {
    if (line.startsWith('+++ b/')) {
      currentFile = line.slice(6);
      continue;
    }
    if (!line.startsWith('+') || line.startsWith('+++')) continue;
    const content = line.slice(1);
    if (currentFile === 'scripts/pre-commit-secret-check.mjs') continue;
    for (const [rule, rx] of SECRET_RULES) {
      if (rx.test(content)) {
        if (rule === 'neon-real-host' && /example/i.test(content)) continue;
        console.error(`[security] Possible ${rule} detected in staged changes of ${currentFile} (value redacted)`);
        failed = true;
      }
    }
  }
}

if (failed) {
  console.error('\nCommit aborted. Unstage sensitive/generated files or replace secrets with environment variables.');
  process.exit(1);
}
