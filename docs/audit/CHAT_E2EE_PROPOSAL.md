# Private chat encryption proposal

**Decision requested** — approve a protocol and recovery model before changing message storage. Current chat is server-readable. TLS, SQLCipher and signed object URLs each protect a different boundary. None provides end-to-end encryption.

## Proposed design

Evaluate [Messaging Layer Security, RFC 9420](https://www.rfc-editor.org/rfc/rfc9420) for group chats using an audited, supported implementation such as OpenMLS with reviewed native bindings. Compare [Signal protocol](https://signal.org/docs/) implementations for direct chat, including multi-device sessions, library support and license obligations. Do not design a new ratchet. Require independent review of the selected library version, platform bindings, identity service and device recovery.

1. Give each installation a signing identity and an encryption credential protected by platform storage. Verify device enrollment with recent authentication and an existing trusted device where available. Expose device changes and safety-number verification. A compromised directory can otherwise substitute keys.
2. Treat each device as a group member. Bind the outing, conversation, epoch, sender device, message UUID and attachment manifest to authenticated protocol data. Serialize membership commits. Rejoin after removal requires a new welcome. Rotate on removals and device revocations. A removed device can retain already decrypted history.
3. Store only ciphertext, protocol headers, ordered membership commits, opaque device mailboxes and delivery metadata on the service. Keep authenticated membership authorization, size limits, deduplication and moderation reporting. Authenticate each epoch before applying offline messages. Bound skipped messages, resync after missed commits and retry without reusing a nonce.
4. Encrypt each attachment locally with an independent random content key using a maintained authenticated streaming construction. Authenticate the manifest, media type, length and digest. Put the key only inside the encrypted message. Use private object storage and short-lived signed transport URLs. Generate previews on device. Server-side transcoding and plaintext inspection would need replacement.
5. Push opaque event IDs only. Fetch ciphertext and decrypt after device unlock. Build local notifications under the lock-screen preview policy. Keep decrypted search and outbox state in the encrypted account cache. Never log plaintext, keys or decoded notifications.
6. Default new devices to future messages. Offer verified device-to-device history transfer or a separately encrypted backup with a user-held recovery key. Password or phone reset alone cannot recover past messages. Document irrecoverable loss, backup revocation and retention.

## Rollout and acceptance

Prototype with synthetic accounts, then review protocol vectors, concurrent membership commits, replay, offline gaps, attachment corruption, device loss, group removal and account recreation. Measure battery, storage, latency and bandwidth on both platforms. Verify server logs, database exports, object storage and push contain no message contents. Metadata such as sender, timing and group association remains visible.

Version conversations explicitly. Never silently downgrade an encrypted conversation. Retain old plaintext history under its prior classification until a separate approved migration or expiry. On rollback freeze new encrypted sends and preserve readable ciphertext, key state and a compatible client. Resolve abuse reporting, key transparency, account recovery, search limitations and user notices before launch.
