// Run only in the disposable ARM64 backend stage, after Prisma generation.
const fs = require("node:fs");
const path = require("node:path");
const root = "/app/backend/node_modules";
if (process.env.YALLA_BUILD_STAGE !== "backend" || !["arm64", "x64"].includes(process.arch) ||
    fs.realpathSync(root) !== root) throw new Error("Unexpected runtime staging tree");
const forbidden = new Set(["prisma", "typescript", "tsx"]);
let bytes = 0;
let files = 0;
function visit(dir) {
  for (const file of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, file.name);
    if (file.isSymbolicLink()) continue;
    if (file.isDirectory()) {
      if (path.basename(dir) === "node_modules" && forbidden.has(file.name)) {
        throw new Error("Unexpected development package: " + file.name);
      }
      visit(full);
      continue;
    }
    // Keep runtime JS, native bindings, all licenses, Prisma schemas and assets.
    const metadata = /(?:\.[cm]?js\.map|\.d\.[cm]?ts(?:\.map)?)$/.test(file.name);
    const orphan = dir.endsWith("/node_modules/@prisma/client/node_modules/.bin") &&
      ["prisma", "tsc", "tsserver"].includes(file.name);
    if (file.isFile() && (metadata || orphan)) {
      bytes += fs.statSync(full).size;
      fs.unlinkSync(full);
      files++;
    }
  }
}
visit(root);
console.log("Removed build metadata", {files,bytes});
