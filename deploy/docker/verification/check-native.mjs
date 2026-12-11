import assert from "node:assert/strict";
import { closeSync, openSync, readSync, readdirSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join } from "node:path";

const require = createRequire("/app/backend/package.json");
const target = process.argv[2];
const expected = { amd64: { node: "x64", elf: 62 }, arm64: { node: "arm64", elf: 183 } }[target];
assert.ok(expected);
assert.equal(process.platform, "linux");
assert.equal(process.arch, expected.node);
assert.equal(process.getuid(), 1000);
const clientPath = dirname(require.resolve("@prisma/client"));
const generated = dirname(require.resolve(".prisma/client/default", { paths: [clientPath] }));
const engine = readdirSync(generated).find(file => file.endsWith(".so.node") && file.startsWith("libquery_engine"));
assert.ok(engine);
const file = openSync(join(generated, engine), "r");
try {
  const header = Buffer.alloc(20);
  assert.equal(readSync(file, header, 0, header.length, 0), header.length);
  assert.equal(header.subarray(0, 4).toString("hex"), "7f454c46");
  assert.equal(header.readUInt16LE(18), expected.elf);
} finally {
  closeSync(file);
}
const bcrypt = require("bcrypt");
assert.ok(bcrypt.compareSync("fixture", bcrypt.hashSync("fixture", 4)));
const sharp = require("sharp");
const png = await sharp({ create: { width: 1, height: 1, channels: 4, background: "#112233" } }).png().toBuffer();
assert.equal(png.subarray(1, 4).toString(), "PNG");
console.log(`linux/${target}, Node ${process.version}, native Prisma ${engine}, bcrypt and Sharp OK`);
