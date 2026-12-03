/** Served voting and deadline concurrency checks on disposable V2. */
import { runV2OutingVerification } from "./run-v2-outing-verification.js";

await runV2OutingVerification("./tests/outing-lifecycle.test.ts", "./tests/voting-concurrency.test.ts");
