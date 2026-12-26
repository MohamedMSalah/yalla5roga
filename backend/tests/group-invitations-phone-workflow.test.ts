import assert from "node:assert/strict";
import { describe, it } from "node:test";
import type { NextFunction, Request, Response } from "express";
import { DEFAULT_APP_DOWNLOAD_URL } from "../src/config/notifications.js";
import { createGroupInviteeLookupLimiter } from "../src/middleware/group-invitee-lookup-limit.middleware.js";
import { tryNormalizePhoneNumber } from "../src/services/phone/normalize-phone.js";
import {
  buildLocalizedGroupInvitationMessage,
  buildWhatsAppClickToChatUrl,
} from "../src/services/whatsapp/invitation-message.js";
import {
  LookupGroupInviteesUseCase,
  MAX_INVITEE_LOOKUP_BATCH,
} from "../src/usecases/groups/lookup-group-invitees.usecase.js";
import { ValidationError } from "../src/utils/errors.js";

const DRIVE_URL =
  "https://drive.google.com/drive/folders/19yohCMPJr9UcoA8UvzYYcxw2-g-euy-W";

describe("Phone-based group invitations — normalization & lookup", () => {
  it("normalizes all Egyptian formats including Arabic-Indic and Persian digits to E.164", () => {
    const inputs = [
      "01012345678",
      "1012345678",
      "+201012345678",
      "00201012345678",
      "010 1234 5678",
      "+20 (10) 1234-5678",
      "٠١٠١٢٣٤٥٦٧٨",
      "۰۱۰۱۲۳۴۵۶۷۸",
    ];
    for (const raw of inputs) {
      assert.equal(tryNormalizePhoneNumber(raw), "+201012345678", `input=${raw}`);
    }
    assert.equal(tryNormalizePhoneNumber("01312345678"), null);
    assert.equal(tryNormalizePhoneNumber("12345"), null);
  });

  it("performs privacy-preserving batch lookup with dedup and self exclusion", async () => {
    const active = new Set(["+201011111111", "+201022222222"]);
    const useCase = new LookupGroupInviteesUseCase(
      {
        findCallerPhone: async () => "+201099999999",
        findActivePhones: async (phones) =>
          new Set(phones.filter((p) => active.has(p))),
      },
      () => DRIVE_URL,
    );

    const res = await useCase.execute({
      callerUserId: "caller-1",
      phones: [
        "01011111111",
        "+201011111111", // duplicate
        "1022222222",
        "00201033333333", // unregistered
        "٠١٠٤٤٤٤٤٤٤٤", // unregistered (Arabic digits)
        "01099999999", // caller self
        "not-a-phone",
      ],
    });

    assert.equal(res.app_download_url, DRIVE_URL);
    assert.deepEqual(res.summary, {
      total: 4,
      registered: 2,
      unregistered: 2,
      excluded_self: 1,
      invalid: 1,
    });
    for (const item of res.results) {
      assert.deepEqual(
        Object.keys(item).sort(),
        ["input", "is_self", "phone", "registered", "valid"],
      );
    }
  });

  it("enforces bounded batch size on invitee lookup", async () => {
    const useCase = new LookupGroupInviteesUseCase({
      findCallerPhone: async () => null,
      findActivePhones: async () => new Set(),
    });
    const tooMany = Array.from(
      { length: MAX_INVITEE_LOOKUP_BATCH + 1 },
      (_, i) => `+20100000${String(i).padStart(4, "0")}`,
    );
    await assert.rejects(
      () => useCase.execute({ callerUserId: "u1", phones: tooMany }),
      ValidationError,
    );
  });

  it("rate-limits repeated lookups and hourly unique phone budgets with 429", () => {
    let now = 1_000_000;
    const limiter = createGroupInviteeLookupLimiter({
      maxRequestsPerWindow: 2,
      windowMs: 60_000,
      maxUniquePhonesPerHour: 3,
      phoneWindowMs: 3_600_000,
      now: () => now,
    });

    const invoke = (uid: string, phones: string[]) => {
      const headers = new Map<string, string>();
      let err: unknown = null;
      const req = {
        user: { uid },
        ip: "127.0.0.1",
        socket: { remoteAddress: "127.0.0.1" },
        body: { phones },
      } as unknown as Request;
      const res = {
        setHeader: (k: string, v: string) => headers.set(k, v),
      } as unknown as Response;
      const next: NextFunction = (e?: unknown) => {
        err = e ?? null;
      };
      limiter(req, res, next);
      return { err: err as { statusCode?: number; code?: string } | null, headers };
    };

    assert.equal(invoke("u1", ["01000000001", "01000000002"]).err, null);
    assert.equal(invoke("u1", ["01000000003"]).err, null);
    const reqLimited = invoke("u1", ["01000000003"]);
    assert.equal(reqLimited.err?.statusCode, 429);
    assert.equal(reqLimited.err?.code, "LOOKUP_RATE_LIMITED");
    assert.ok(Number(reqLimited.headers.get("Retry-After")) >= 1);

    // Advance past request window, still within hourly phone budget.
    now += 61_000;
    const phoneLimited = invoke("u1", ["01000000004"]);
    assert.equal(phoneLimited.err?.statusCode, 429);
    assert.equal(phoneLimited.err?.code, "LOOKUP_PHONE_BUDGET_EXCEEDED");
  });

  it("builds localized Arabic and English WhatsApp messages using the permanent Drive URL", () => {
    assert.equal(DEFAULT_APP_DOWNLOAD_URL, DRIVE_URL);

    const ar = buildLocalizedGroupInvitationMessage({
      inviterName: "محمد",
      groupName: "Weekend Friends",
      downloadUrl: DRIVE_URL,
      locale: "ar",
    });
    assert.match(ar, /🎉 يلا خروجة!/);
    assert.match(ar, /محمد عازمك تنضم لجروب Weekend Friends/);
    assert.match(ar, /هتلاقي دعوتك مستنياك في الإشعارات/);
    assert.ok(ar.includes(DRIVE_URL));
    assert.equal(ar.includes("play.google.com"), false);
    assert.equal(ar.includes("+20"), false);

    const en = buildLocalizedGroupInvitationMessage({
      inviterName: "Mohamed",
      groupName: "Weekend Friends",
      downloadUrl: DRIVE_URL,
      locale: "en",
    });
    assert.match(en, /🎉 Join us on Yalla 5roga!/);
    assert.match(en, /Mohamed invited you to join Weekend Friends\./);
    assert.match(en, /waiting in your notifications\./);
    assert.ok(en.includes(DRIVE_URL));
    assert.equal(en.includes("play.google.com"), false);

    const wa = new URL(buildWhatsAppClickToChatUrl("+201012345678", en));
    assert.equal(wa.origin, "https://wa.me");
    assert.equal(wa.pathname, "/201012345678");
    assert.equal(wa.searchParams.get("text"), en);
  });
});
