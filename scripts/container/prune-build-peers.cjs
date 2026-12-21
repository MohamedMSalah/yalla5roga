// pnpm installs Prisma CLI and TypeScript even under --prod as optional
// peers of @prisma/client. Follow the isolated pnpm graph without those
// build-only peer edges. Operates only in a disposable Linux build stage.
const fs = require("node:fs");
const path = require("node:path");
const modules = path.resolve("node_modules");
if (modules !== "/app/backend/node_modules" || process.env.YALLA_BUILD_STAGE !== "runtime") {
  throw new Error("Only run in the isolated Docker build stage");
}
const store = path.join(modules, ".pnpm");
const reachable = new Set();
function visit(link) {
  const dir = fs.realpathSync(link);
  if (!dir.startsWith(store + "/")) throw new Error("Unexpected pnpm layout");
  const entry = path.relative(store, dir).split("/")[0];
  if (reachable.has(entry)) return;
  reachable.add(entry);
  const siblings = path.join(store, entry, "node_modules");
  const pkg = JSON.parse(fs.readFileSync(path.join(dir, "package.json")));
  for (const name of Object.keys({ ...pkg.dependencies, ...pkg.optionalDependencies, ...pkg.peerDependencies })) {
    const dependency = path.join(siblings, name);
    if (!fs.existsSync(dependency)) continue;
    if (pkg.name === "@prisma/client" && ["typescript", "prisma"].includes(name)) {
      if (!fs.lstatSync(dependency).isSymbolicLink()) throw new Error("Unexpected peer layout");
      fs.unlinkSync(dependency);
    } else visit(dependency);
  }
}
for (const name of Object.keys(require(path.resolve("package.json")).dependencies)) {
  visit(path.join(modules, name));
}
for (const item of fs.readdirSync(store)) {
  if (!reachable.has(item)) fs.rmSync(path.join(store, item), { recursive: true, force: true });
}
if ([...reachable].some(name => /^(prisma|typescript|tsx)@/.test(name))) {
  throw new Error("Unexpected build dependency in production");
}
console.log("Runtime packages retained:", reachable.size);
