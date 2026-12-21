import assert from "node:assert/strict";
import test from "node:test";
import {
  canonicalizeMentions,
  mentionedUserIds,
} from "../src/services/chat/chat-mentions.js";
import { ValidationError } from "../src/utils/errors.js";

const outing = { id: "11111111-1111-4111-8111-111111111111" };

test("canonicalizeMentions replaces spoofed names with canonical active user names", async () => {
  const result = await canonicalizeMentions(
    "Hey <@user-1|Wrong%20Name>, let's meet!",
    outing,
    {
      listParticipantIds: async () => ["user-1", "user-2"],
      findActiveUsers: async () => [{ id: "user-1", name: "Ahmed" }],
    },
  );
  assert.equal(result, "Hey <@user-1|Ahmed>, let's meet!");
  assert.deepEqual(mentionedUserIds(result), ["user-1"]);
});

test("canonicalizeMentions keeps distinct user IDs for duplicate display names", async () => {
  const result = await canonicalizeMentions(
    "<@user-1|Ahmed> and <@user-2|Ahmed>",
    outing,
    {
      listParticipantIds: async () => ["user-1", "user-2"],
      findActiveUsers: async () => [
        { id: "user-1", name: "Ahmed" },
        { id: "user-2", name: "Ahmed" },
      ],
    },
  );
  assert.equal(result, "<@user-1|Ahmed> and <@user-2|Ahmed>");
  assert.deepEqual(mentionedUserIds(result), ["user-1", "user-2"]);
});

test("canonicalizeMentions rejects non-participants and inactive or missing users", async () => {
  await assert.rejects(
    canonicalizeMentions("<@outsider|Bob>", outing, {
      listParticipantIds: async () => ["user-1"],
      findActiveUsers: async () => [{ id: "outsider", name: "Bob" }],
    }),
    ValidationError,
  );

  await assert.rejects(
    canonicalizeMentions("<@user-1|Ahmed>", outing, {
      listParticipantIds: async () => ["user-1"],
      findActiveUsers: async () => [],
    }),
    ValidationError,
  );
});

test("canonicalizeMentions rejects malformed encoding, blank IDs, and over 50 mentions", async () => {
  assert.throws(() => mentionedUserIds("<@%E0%A4%A|Bad>"), ValidationError);

  await assert.rejects(
    canonicalizeMentions("<@%20|Blank>", outing, {
      listParticipantIds: async () => [" "],
      findActiveUsers: async () => [{ id: " ", name: "Blank" }],
    }),
    ValidationError,
  );

  const manyIds = Array.from({ length: 51 }, (_, i) => `u${i}`);
  const manyText = manyIds.map((id) => `<@${id}|User>`).join(" ");
  await assert.rejects(
    canonicalizeMentions(manyText, outing, {
      listParticipantIds: async () => manyIds,
      findActiveUsers: async () => manyIds.map((id) => ({ id, name: "User" })),
    }),
    ValidationError,
  );
});

test("plain messages without mention metadata pass through unchanged", async () => {
  const plain = "See everyone at 8 PM!";
  const result = await canonicalizeMentions(plain, outing, {
    listParticipantIds: async () => {
      assert.fail("should not query participants when no mention tokens exist");
    },
    findActiveUsers: async () => {
      assert.fail("should not query users when no mention tokens exist");
    },
  });
  assert.equal(result, plain);
  assert.deepEqual(mentionedUserIds(plain), []);
});
