import {
  DeleteObjectCommand,
  GetObjectCommand,
  HeadBucketCommand,
  HeadObjectCommand,
  ListObjectsV2Command,
  PutObjectCommand,
  S3Client,
} from "@aws-sdk/client-s3";
import { getSignedUrl } from "@aws-sdk/s3-request-presigner";
import { getMediaConfig } from "../../config/media.js";
import type {
  MediaStorageAdapter,
  PresignedGet,
  PresignedPut,
  StoredObject,
} from "./storage-adapter.js";

/**
 * Real Cloudflare R2 adapter using the S3-compatible API.
 *
 * Constructed only when the media config resolves `provider = "r2"` (all
 * credentials present). Presigned PUT/GET URLs are signed by this process;
 * the client then talks to R2 directly so binaries never pass through the
 * backend or Neon.
 */
export class R2StorageAdapter implements MediaStorageAdapter {
  readonly name = "r2";

  private readonly client: S3Client;
  private readonly bucket: string;

  constructor(
    options: {
      accountId: string;
      accessKeyId: string;
      secretAccessKey: string;
      bucket: string;
      privateReads?: boolean;
      endpoint?: string | null;
    } = (() => {
      const config = getMediaConfig();
      if (config.provider !== "r2" || !config.r2.accountId || !config.r2.accessKeyId ||
        !config.r2.secretAccessKey || !config.r2.bucket) {
        throw new Error(
          "R2StorageAdapter requires R2_ACCOUNT_ID, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY and R2_BUCKET_NAME",
        );
      }
      return {
        accountId: config.r2.accountId,
        accessKeyId: config.r2.accessKeyId,
        secretAccessKey: config.r2.secretAccessKey,
        bucket: config.r2.bucket,
        endpoint: config.r2.endpoint,
      };
    })(),
  ) {
    this.bucket = options.bucket;
    this.privateReads = options.privateReads ?? true;
    this.client = new S3Client({
      region: "auto",
      forcePathStyle: true,
      maxAttempts: 2,
      // Prevent AWS SDK v3.729+ from injecting x-amz-checksum-crc32=AAAAAA==
      // into presigned PUT URLs, which Cloudflare R2 rejects with HTTP 400.
      requestChecksumCalculation: "WHEN_REQUIRED",
      responseChecksumValidation: "WHEN_REQUIRED",
      endpoint: options.endpoint ?? `https://${options.accountId}.r2.cloudflarestorage.com`,
      credentials: {
        accessKeyId: options.accessKeyId,
        secretAccessKey: options.secretAccessKey,
      },
    });
  }

  private readonly privateReads: boolean;

  async createPresignedPutUrl(input: {
    key: string;
    contentType: string;
    contentLength?: number;
    ttlSeconds: number;
  }): Promise<PresignedPut> {
    const command = new PutObjectCommand({
      Bucket: this.bucket,
      Key: input.key,
      ContentType: input.contentType,
      ...(input.contentLength ? { ContentLength: input.contentLength } : {}),
    });
    const expiresAt = new Date(Date.now() + input.ttlSeconds * 1000);
    const url = await getSignedUrl(this.client, command, {
      expiresIn: input.ttlSeconds,
      signableHeaders: new Set(["content-type", "content-length"]),
    });
    return { url, expiresAt, key: input.key };
  }

  async createPresignedGetUrl(input: {
    key: string;
    ttlSeconds: number;
  }): Promise<PresignedGet> {
    const command = new GetObjectCommand({
      Bucket: this.bucket,
      Key: input.key,
      ...(this.privateReads ? { ResponseCacheControl: "private, no-store" } : {}),
    });
    const expiresAt = new Date(Date.now() + input.ttlSeconds * 1000);
    const url = await getSignedUrl(this.client, command, {
      expiresIn: input.ttlSeconds,
    });
    return { url, expiresAt, key: input.key };
  }

  async stat(key: string): Promise<StoredObject | null> {
    try {
      const head = await this.client.send(
        new HeadObjectCommand({ Bucket: this.bucket, Key: key }), { abortSignal: AbortSignal.timeout(8000) },
      );
      return {
        key,
        size: head.ContentLength ?? 0,
        contentType: head.ContentType ?? null,
        lastModified: head.LastModified ?? null,
        etag: head.ETag ?? null,
      };
    } catch (error) {
      const name = (error as { name?: string }).name;
      // SDK distinguishes 404 (NotFound / 404) from transport failures.
      if (name === "NotFound" || name === "NoSuchKey") return null;
      throw error;
    }
  }

  async probe(): Promise<void> {
    await this.client.send(new HeadBucketCommand({ Bucket: this.bucket }), { abortSignal: AbortSignal.timeout(5000) });
  }

  async list(prefix: string, limit: number) {
    if (!prefix || !Number.isSafeInteger(limit) || limit <= 0) throw new Error("Invalid R2 inventory scope");
    const objects: Array<{ key: string; size: number; lastModified: Date | null }> = [];
    let continuation: string | undefined;
    do {
      const page = await this.client.send(new ListObjectsV2Command({ Bucket: this.bucket, Prefix: prefix,
        MaxKeys: Math.min(limit - objects.length, 1000), ContinuationToken: continuation }),
      { abortSignal: AbortSignal.timeout(12_000) });
      for (const object of page.Contents ?? []) {
        if (!object.Key?.startsWith(prefix)) throw new Error("R2 returned an object outside the inventory scope");
        objects.push({ key: object.Key, size: object.Size ?? 0, lastModified: object.LastModified ?? null });
      }
      if (objects.length > limit || (page.IsTruncated && (!page.Contents?.length || !page.NextContinuationToken ||
          page.NextContinuationToken === continuation || objects.length >= limit))) {
        throw new Error("R2 inventory exceeded the safe scan limit");
      }
      continuation = page.IsTruncated ? page.NextContinuationToken : undefined;
    } while (continuation);
    return objects;
  }

  async read(key: string, maxBytes: number): Promise<Buffer | null> {
    const signal = AbortSignal.timeout(12000);
    try {
      const object = await this.client.send(new GetObjectCommand({ Bucket: this.bucket, Key: key }),
        { abortSignal: signal });
      const source = object.Body;
      if (!source || !("destroy" in source)) return null;
      if (!object.ContentLength || object.ContentLength > maxBytes) {
        source.destroy();
        return null;
      }
      const chunks: Buffer[] = [];
      let size = 0;
      const abort = () => source.destroy(new Error("R2 read timed out"));
      signal.addEventListener("abort", abort, { once: true });
      try {
        if (signal.aborted) abort();
        for await (const chunk of source) {
          size += chunk.length;
          if (size > maxBytes) return null;
          chunks.push(chunk);
        }
        return Buffer.concat(chunks, size);
      } finally {
        signal.removeEventListener("abort", abort);
      }
    } catch (error) {
      if (["NotFound", "NoSuchKey"].includes((error as Error).name)) return null;
      throw error;
    }
  }

  async write(key: string, bytes: Buffer, mimeType: string): Promise<void> {
    await this.put(key, bytes, mimeType,
      this.privateReads ? "private, no-store" : "public, max-age=31536000, immutable");
  }

  /** Conditional PUT for a public immutable file or its mutable manifest. */
  async writeConditional(key: string, bytes: Buffer, mimeType: string, cacheControl: string,
    expectedEtag: string | null): Promise<boolean> {
    try {
      await this.put(key, bytes, mimeType, cacheControl, expectedEtag);
      return true;
    } catch (error) {
      if ((error as { $metadata?: { httpStatusCode?: number } }).$metadata?.httpStatusCode === 412) return false;
      throw error;
    }
  }

  private async put(key: string, bytes: Buffer, mimeType: string, cacheControl: string,
    expectedEtag?: string | null): Promise<void> {
    await this.client.send(new PutObjectCommand({
      Bucket: this.bucket, Key: key, Body: bytes, ContentType: mimeType,
      CacheControl: cacheControl,
      ...(expectedEtag === null ? { IfNoneMatch: "*" } : expectedEtag ? { IfMatch: expectedEtag } : {}),
    }), { abortSignal: AbortSignal.timeout(expectedEtag === undefined ? 12000 : 60000) });
  }

  async delete(key: string): Promise<void> {
    await this.client.send(
      new DeleteObjectCommand({ Bucket: this.bucket, Key: key }), { abortSignal: AbortSignal.timeout(8000) },
    );
  }
}
