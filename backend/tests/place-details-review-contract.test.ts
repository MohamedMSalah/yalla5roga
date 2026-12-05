import { test } from "node:test";
import assert from "node:assert/strict";
import { placeRatingBody, reviewPageQuery } from "../src/validators/places/place-review.validator.js";

const first = "11111111-1111-4111-8111-111111111111";
const second = "22222222-2222-4222-8222-222222222222";

test("review filters accept bounded rating, sort and photos", () => {
  assert.deepEqual(reviewPageQuery.parse({ sort: "highest", rating: "5", withPhotos: "true" }), {
    limit: 15, sort: "highest", rating: 5, withPhotos: "true",
  });
  for (const query of [{ rating: "0" }, { rating: "6" }, { sort: "popular" }, { limit: "51" }]) {
    assert.equal(reviewPageQuery.safeParse(query).success, false);
  }
});

test("review photos are unique, bounded and linked to a valid rating", () => {
  assert.deepEqual(placeRatingBody.parse({ rating: 4, reviewText: "Good", imageIds: [first, second] }).imageIds,
    [first, second]);
  for (const body of [
    { rating: 0, imageIds: [first] },
    { rating: 5, imageIds: [first, first] },
    { rating: 5, imageIds: [first, second, first, second, first] },
    { rating: 5, imageIds: ["not-a-uuid"] },
  ]) assert.equal(placeRatingBody.safeParse(body).success, false);
});
