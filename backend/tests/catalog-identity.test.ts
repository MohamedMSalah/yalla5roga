import assert from "node:assert/strict";
import {test} from "node:test";
import {compactRequest} from "../src/services/places/compact-discovery.js";
import {decodeCompactChangeCursor,encodeChangeCursor} from "../src/services/places/catalog-cursor.js";
import {placeIdParamsSchema} from "../src/validators/places/place.validator.js";
import {contributionBody} from "../src/validators/places/place-contribution.validator.js";

test("imported IDs survive details, filtering, cursors and separate branch reports",()=>{
  const id="5bde5366-a95c-5352-9646-01633e7b6252";
  const area="21c352c2-04f1-3136-44b1-e0100654c9fb";
  assert.equal(placeIdParamsSchema.parse({id:area}).id,area);
  assert(compactRequest.safeParse({mode:"search",text:"museum",area}).success);
  const cursor={format:"compact",generation:id,kind:"area",id:area,revision:"17"} as const;
  assert.deepEqual(decodeCompactChangeCursor(encodeChangeCursor(cursor)),cursor);
  const report={kind:"duplicate",placeId:area,duplicateOf:id,details:"same store identifier"};
  assert(contributionBody.safeParse(report).success);
  assert(!contributionBody.safeParse({...report,duplicateOf:area.toUpperCase()}).success);
  assert(!placeIdParamsSchema.safeParse({id:area+"x"}).success);
  assert(!compactRequest.safeParse({mode:"search",text:"museum",area:"bad"}).success);
});
