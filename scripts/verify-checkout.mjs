import { execFileSync, spawnSync } from 'node:child_process';
import { existsSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const [mode, ...extra] = process.argv.slice(2);
if (extra.length || (mode && !['--sync-local', '--check-local'].includes(mode))) {
  console.error('Usage: node scripts/verify-checkout.mjs [--sync-local|--check-local]');
  process.exit(2);
}

try {
  const ignored = execFileSync('git', [
    'ls-files', '--cached', '--ignored', '--exclude-from=.gitignore', '--deduplicate', '-z',
  ], { cwd: root, encoding: 'utf8' }).split('\0').filter(Boolean);

  if (ignored.length) {
    for (const path of ignored) console.error('Tracked file matches the root .gitignore: ' + JSON.stringify(path));
    process.exit(1);
  }

  if (!mode) {
    console.log('No tracked files match the root .gitignore.');
  } else {
    const directory = new URL('../.agents/', import.meta.url);
    const manager = fileURLToPath(new URL('scripts/ai-config.mjs', directory));
    if (!existsSync(directory)) {
      console.log('Optional local configuration is absent. Repository privacy check passed.');
    } else {
      if (!existsSync(manager)) throw new Error('Restore the private configuration manager from the local backup.');
      const result = spawnSync(process.execPath, [manager, mode === '--sync-local' ? '--sync' : '--check'], {
        cwd: root, stdio: 'inherit',
      });
      if (result.error) throw result.error;
      process.exitCode = result.status ?? 1;
    }
  }
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
}
