type Schema = Record<string, unknown>;
type Spec = { paths: Record<string, unknown>; components: { schemas: Record<string, Schema> } };

export function extendContributionsOpenApi(spec: Spec) {
  const uuid = { type: "string", format: "uuid" };
  const text = (minLength: number, maxLength: number) => ({ type: "string", minLength, maxLength });
  const object = (properties: Schema, required = Object.keys(properties)) =>
    ({ type: "object", required, additionalProperties: false, properties });
  const kinds = ["new_place", "correction", "closed", "prohibited", "duplicate"];
  const submission = { oneOf: kinds.map(kind => {
    const fields = kind === "new_place" ? {
      name: text(2, 200), address: text(2, 1000), categoryId: text(1, 64),
      latitude: { type: "number", minimum: 21, maximum: 32 }, longitude: { type: "number", minimum: 24, maximum: 37 },
    } : { placeId: uuid, ...(kind === "duplicate" && { duplicateOf: uuid }) };
    return object({ kind: { type: "string", enum: [kind] }, ownerClaim: { type: "boolean", default: false },
      details: text(10, 1000), ...fields }, ["kind", "details", ...Object.keys(fields).filter(key => key !== "address")]);
  }) };
  spec.components.schemas.PlaceContribution = submission;
  const evidence = { $ref: "#/components/schemas/PlaceContribution" };
  const date = { type: "string", format: "date-time" };
  const receipt = { id: uuid, kind: { type: "string", enum: kinds },
    status: { type: "string", enum: ["pending", "approved", "rejected"] }, createdAt: date, reviewedAt: { ...date, nullable: true } };
  const list = object({ items: { type: "array", items: object({ ...receipt, evidence }) }, nextCursor: { ...uuid, nullable: true } });
  const page = [{ in: "query", name: "limit", schema: { type: "integer", minimum: 1, maximum: 50, default: 20 } },
    { in: "query", name: "cursor", schema: uuid }];
  function operation(operationId: string, summary: string, data: Schema, parameters: Schema[], body?: Schema) {
    const responses: Schema = { 200: { description: "Private contribution response", content: {
      "application/json": { schema: object({ success: { type: "boolean" }, data }) },
    } } };
    for (const [code, name] of Object.entries({ 400: "BadRequest", 401: "Unauthorized", 403: "Forbidden",
      404: "NotFound", 409: "Conflict", 429: "TooManyRequests", 500: "InternalServerError" })) {
      responses[code] = { $ref: "#/components/responses/" + name };
    }
    return { operationId, summary, tags: ["Places"], parameters, responses, security: [{ bearerAuth: [] }],
      description: "Private review only. Ownership is self-declared. Approval never publishes or updates a branch.",
      ...(body && { requestBody: { required: true, content: { "application/json": { schema: body } } } }) };
  }
  const base = "/api/places/contributions";
  spec.paths[base] = {
    get: operation("getMyPlaceContributions", "List your own contributions", list, page),
    post: operation("submitPlaceContribution", "Submit a branch, correction or report", object(receipt), [], evidence),
  };
  spec.paths[base + "/queue"] = {
    get: operation("listPlaceContributionQueue", "List pending contributions by others (curators)", list, page),
  };
  spec.paths[base + "/{id}/decision"] = {
    patch: operation("decidePlaceContribution", "Review a pending contribution once (curators)", object(receipt),
      [{ in: "path", name: "id", required: true, schema: uuid }],
      object({ status: { type: "string", enum: ["approved", "rejected"] }, reason: text(10, 500) })),
  };
}
