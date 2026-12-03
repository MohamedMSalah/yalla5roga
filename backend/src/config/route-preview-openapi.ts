import { z } from "zod";
import { travelEstimateStatuses } from "../types/routing/routing-provider.js";
import { transportationModes } from "../types/users/transportation.types.js";
import { routePreviewSchema } from "../types/routing/route-preview.js";

type Spec = { paths: Record<string, unknown>; components: { schemas: Record<string, unknown> } };

export function extendRoutePreviewOpenApi(spec: Spec) {
  const { $schema: _schema, ...preview } = z.toJSONSchema(routePreviewSchema, { target: "openapi-3.0" });
  spec.components.schemas.RoutePreview = {
    ...preview,
    description: "Caller-only route preview. All GeoJSON positions are [longitude, latitude]. Expiry bounds reuse of the response.",
  };
  const parameter = (name: string, location = "path", schema: object = { type: "string", format: "uuid" }) =>
    ({ name, in: location, required: true, schema });
  const meetupInputVersion = {
    ...parameter("input_version", "query", { type: "integer", minimum: 1, maximum: Number.MAX_SAFE_INTEGER }),
    description: "Current meetup input version from the outer search or calculation result.",
  };
  for (const [path, operationId, parameters] of [
    ["/api/outings/{outingId}/my-route", "getMyOutingRoute", [parameter("outingId")]],
    ["/api/smart-meetups/{sessionId}/recommendations/{placeId}/my-route", "getMyMeetupRoute",
      [parameter("sessionId"), parameter("placeId"), parameter("calculation_id", "query"),
        meetupInputVersion]],
  ] as const) {
    spec.paths[path] = { get: {
      operationId, parameters, tags: ["Routing"], security: [{ bearerAuth: [] }],
      summary: "Read your personal route preview",
      description: "Uses your authorized effective starting location and the server-resolved destination. Uses the caller’s explicit contextual routing consent and returns a LineString only on this route preview operation. Road data Â© OpenStreetMap contributors (ODbL).",
      responses: {
        200: {
          description: "Private, non-cacheable preview",
          headers: { "Cache-Control": { schema: { type: "string", example: "private, no-store" } } },
          content: { "application/json": { schema: { type: "object", required: ["success", "data"],
            properties: { success: { type: "boolean" }, data: { $ref: "#/components/schemas/RoutePreview" } } } } },
        },
        400: { description: "Invalid parameters or unexpected inputs" },
        401: { description: "Authentication required" },
        403: { description: "Caller does not have access to the context" },
        404: { description: "Context or recommendation not found" },
        409: { description: "Expired context, stale meetup calculation, or unavailable destination" },
      },
    } };
  }
  const travelEstimate = z.object({
    participant_id: z.string(), place_id: z.uuid(), transportation_mode: z.enum(transportationModes).nullable(),
    duration_seconds: z.number().nonnegative().nullable(), distance_meters: z.number().nonnegative().nullable(),
    status: z.enum(travelEstimateStatuses), reason_code: z.string().nullable(),
    estimate_quality: z.literal("ESTIMATED").nullable(), calculated_at: z.iso.datetime(),
    routing_graph_version: z.string().nullable(),
  });
  const { $schema: _estimateSchema, ...estimate } = z.toJSONSchema(travelEstimate, { target: "openapi-3.0" });
  spec.components.schemas.MeetupTravelEstimate = estimate;
  const { $schema: _travelSchema, ...travel } = z.toJSONSchema(z.object({
    calculation_id: z.uuid(), input_version: z.number().int().positive(), expires_at: z.iso.datetime(),
    estimates: z.array(travelEstimate),
  }), { target: "openapi-3.0" });
  spec.components.schemas.MyMeetupTravelEstimates = travel;
  spec.paths["/api/smart-meetups/{sessionId}/results/my-travel-estimates"] = { get: {
    operationId: "getMyMeetupTravelEstimates", tags: ["Routing"], security: [{ bearerAuth: [] }],
    summary: "Read your travel estimates for the current Smart Meetup recommendations",
    description: "The backend batches authorized participant inputs. Only the caller's estimates are returned. "
      + "Travel metrics are informational. Absent measurements are null. Metro matrices are unsupported.",
      parameters: [parameter("sessionId"), parameter("calculation_id", "query"), meetupInputVersion],
    responses: {
      200: {
        description: "Private estimates in recommendation order",
        headers: { "Cache-Control": { schema: { type: "string", example: "private, no-store" } } },
        content: { "application/json": { schema: { type: "object", required: ["success", "data"],
          properties: { success: { type: "boolean" }, data: { $ref: "#/components/schemas/MyMeetupTravelEstimates" } } } } },
      },
      400: { description: "Invalid parameters or unexpected inputs" },
      401: { description: "Authentication required" },
      403: { description: "Current group membership or standalone ownership required" },
      404: { description: "Meetup not found" },
      409: { description: "Closed meetup or stale calculation" },
    },
  } };

}
