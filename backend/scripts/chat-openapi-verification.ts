/** Served outing chat HTTP and Socket.IO checks on disposable V2. */
import { runV2OutingVerification } from "./run-v2-outing-verification.js";

await runV2OutingVerification("./tests/chat-offline-retry.test.ts");
