import { S3Client, PutObjectCommand, ListObjectsV2Command, DeleteObjectCommand, GetObjectCommand, HeadObjectCommand } from "@aws-sdk/client-s3";
import { createReadStream, createWriteStream, existsSync, readFileSync, statSync } from "node:fs";
import { basename } from "node:path";
import { pipeline } from "node:stream/promises";
import { parseEnv } from "node:util";

// Canonical version-controlled copy of /opt/yalla5roga/deploy/db/r2-backup.mjs (zero embedded secrets).
const defaultEnvFile = existsSync("/etc/yalla5roga/selfhosted/backend.env")
  ? "/etc/yalla5roga/selfhosted/backend.env"
  : "/etc/yalla5roga/production.env";
const envFile = process.env.R2_ENV_FILE || defaultEnvFile;
const env = parseEnv(readFileSync(envFile, "utf8"));
const prefix = (process.env.R2_BACKUP_PREFIX || "backups/postgres").replace(/^\/+|\/+$/g, "");
const bucket = env.R2_BUCKET_NAME;
if (!bucket || !env.R2_ACCOUNT_ID || !env.R2_ACCESS_KEY_ID || !env.R2_SECRET_ACCESS_KEY) {
  throw new Error(`Missing R2 configuration in ${envFile}`);
}
const endpoint = env.R2_ENDPOINT || `https://${env.R2_ACCOUNT_ID}.r2.cloudflarestorage.com`;
const client = new S3Client({
  region: "auto",
  endpoint,
  credentials: {
    accessKeyId: env.R2_ACCESS_KEY_ID,
    secretAccessKey: env.R2_SECRET_ACCESS_KEY,
  },
});

const [cmd, ...args] = process.argv.slice(2);
if (cmd === "upload") {
  const [encFile, sumFile] = args;
  if (!encFile || !sumFile) throw new Error("Usage: upload <file.age> <file.sha256>");
  for (const f of [encFile, sumFile]) {
    const key = `${prefix}/${basename(f)}`;
    const size = statSync(f).size;
    await client.send(new PutObjectCommand({
      Bucket: bucket,
      Key: key,
      Body: createReadStream(f),
      ContentLength: size,
      ContentType: f.endsWith(".age") ? "application/octet-stream" : "text/plain; charset=utf-8",
    }));
    const head = await client.send(new HeadObjectCommand({ Bucket: bucket, Key: key }));
    if (Number(head.ContentLength) !== size) {
      throw new Error(`Size mismatch for ${key}: local=${size} remote=${head.ContentLength}`);
    }
    console.log(JSON.stringify({ uploaded: key, bytes: size, etag: head.ETag }));
  }
  const retentionDays = Number(process.env.R2_RETENTION_DAYS || 14);
  if (retentionDays >= 1) {
    const cutoff = Date.now() - retentionDays * 86400_000;
    const listed = await client.send(new ListObjectsV2Command({ Bucket: bucket, Prefix: `${prefix}/` }));
    for (const obj of listed.Contents ?? []) {
      if (obj.Key && obj.LastModified && obj.LastModified.getTime() < cutoff) {
        await client.send(new DeleteObjectCommand({ Bucket: bucket, Key: obj.Key }));
        console.log(JSON.stringify({ pruned: obj.Key }));
      }
    }
  }
} else if (cmd === "list") {
  const listed = await client.send(new ListObjectsV2Command({ Bucket: bucket, Prefix: `${prefix}/` }));
  const items = (listed.Contents ?? []).map(o => ({ key: o.Key, bytes: o.Size, lastModified: o.LastModified }));
  console.log(JSON.stringify({ bucket, prefix, count: items.length, items }, null, 2));
} else if (cmd === "download") {
  const [key, dest] = args;
  if (!key || !dest) throw new Error("Usage: download <key> <dest>");
  const res = await client.send(new GetObjectCommand({ Bucket: bucket, Key: key }));
  await pipeline(res.Body, createWriteStream(dest));
  console.log(JSON.stringify({ downloaded: key, dest, bytes: statSync(dest).size }));
} else {
  throw new Error("Commands: upload | list | download");
}
