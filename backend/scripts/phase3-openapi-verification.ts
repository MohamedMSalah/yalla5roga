/** Served outing snapshots and atomic ballots on disposable V2. */
import { runV2OutingVerification } from "./run-v2-outing-verification.js";

await runV2OutingVerification("./tests/map-outing-create.test.ts", "./tests/outing-location-snapshot.test.ts");
