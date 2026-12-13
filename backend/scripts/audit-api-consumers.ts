import { readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { routeInventory, swaggerCoverage } from "../src/app.js";
import { swaggerSpec } from "../src/config/swagger.js";

const lib = fileURLToPath(new URL("../../flutter/lib/", import.meta.url));
const constantsFile = path.join(lib, "core/constants/api_constants.dart");
const constantSource = readFileSync(constantsFile, "utf8");
const constants = new Map<string, string>();
function expand(expression: string) {
  return expression.replace(/\$\{Uri\.encodeComponent\([^{}]*\)\}/g, ":param").replace(/\$\{(?:ApiConstants\.)?(\w+)(?:\([^{}]*\))?\}|\$(\w+)/g,
    (_match, expressionName, bareName) => constants.get(expressionName ?? bareName) ?? ":param");
}
for (const match of constantSource.matchAll(/static\s+(?:const\s+(?:String\s+)?|String\s+)(\w+)(?:\([^)]*\))?\s*(?:=|=>)\s*'([^']+)'/g)) {
  constants.set(match[1]!, match[2]!);
}
for (const [name, expression] of constants) {
  let expanded = expression;
  // Some paths reference a constant declared later in the same file.
  for (let i = 0; i < 4; i++) expanded = expand(expanded);
  constants.set(name, expanded);
}
function* dartFiles(dir: string): Iterable<string> {
  for (const item of readdirSync(dir, { withFileTypes: true })) {
    const file = path.join(dir, item.name);
    if (item.isDirectory()) yield* dartFiles(file);
    else if (item.name.endsWith(".dart") && file !== constantsFile) yield file;
  }
}

const transactions: { verb: string; path: string; consumer: string }[] = [];
const references: { path: string; consumer: string }[] = [];
function candidates(expression: string, file: string) {
  const param = ":param";
  if (expression.endsWith("/$kind") && file.endsWith("discover_remote_datasource.dart")) {
    return ["categories", "vibes"].map(kind => expand(expression.replace("$kind", kind)));
  }
  return [expand(expression.replace(/\$\{Uri\.encodeComponent\([^{}]*\)\}/g, param))];
}
for (const file of dartFiles(lib)) {
  const source = readFileSync(file, "utf8");
  const consumer = path.relative(lib, file).replaceAll("\\", "/");
  if (!(consumer.includes("/data/") || /^core\/media\//.test(consumer))) continue;
  const offset = (index: number) => source.slice(0, index).split("\n").length;
  const routeExpression = /(?:'((?:\/api\/|\$\{ApiConstants\.)[^'\n]+)'|ApiConstants\.(\w+)(?:\([^\n;]*?\))?)/g;
  for (const match of source.matchAll(routeExpression)) {
    const routes = match[1] ? candidates(match[1], file) : [constants.get(match[2]!) ?? ""];
    const before = source.slice(Math.max(0, match.index - 240), match.index);
    const verb = /\.(get|post|put|patch|delete)(?:<[^\n]*>)?\(\s*$/.exec(before)?.[1]?.toUpperCase();
    for (const candidate of routes) {
      if (!candidate.startsWith("/api/")) continue;
      const consumerLocation = `${consumer}:${offset(match.index)}`;
      if (verb) transactions.push({ verb, path: candidate, consumer: consumerLocation });
      else references.push({ path: candidate, consumer: consumerLocation });
    }
  }
}
const shape = (value: string) => value.replace(/:[^/]+/g, ":param");
const manual: Record<string, string> = {
  "POST /api/auth/login": "features/auth/data/datasources/auth_remote_datasource.dart (shared _postSession)",
  "POST /api/auth/signup": "features/auth/data/datasources/auth_remote_datasource.dart (shared _postSession)",
  "POST /api/auth/recovery/start": "features/auth/data/repositories/auth_repository_impl.dart → auth_remote_datasource.dart (recovery)",
  "POST /api/auth/recovery/verify": "features/auth/data/repositories/auth_repository_impl.dart → auth_remote_datasource.dart (recovery)",
  "POST /api/auth/recovery/reset": "features/auth/data/repositories/auth_repository_impl.dart → auth_remote_datasource.dart (recovery)",
  "DELETE /api/groups/:id/members/:userId": "features/groups/data/datasources/groups_remote_datasource.dart (removeMember, leaveGroup)",
  "DELETE /api/groups/:id/pending-memberships/:invitationId": "features/groups/data/datasources/groups_remote_datasource.dart (remove pending member)",
  "POST /api/outings/:id/invitations/accept": "features/outings/data/datasources/outings_remote_datasource.dart and the interactive notification handler",
  "POST /api/outings/:id/invitations/decline": "features/outings/data/datasources/outings_remote_datasource.dart and the interactive notification handler",
  "POST /api/outings/:id/vote-options": "No Flutter write call located. Creation embeds initial options in POST /api/outings.",
  "PUT /api/outings/:id/vote-options": "No Flutter write call located. Revote writes through POST /api/outings/:id/voting/revote.",
  "POST /api/places": "No Flutter write call located. Device-local places use SQLite.",
  "POST /api/users/sync": "features/auth/data/datasources/auth_remote_datasource.dart (shared _postUser)",
  "DELETE /api/groups/:id": "features/groups/data/datasources/groups_remote_datasource.dart (delete with detail path)",
  "PATCH /api/outings/:outingId/messages/:messageId": "features/chat/data/datasources/outing_chat_remote_datasource.dart (editMessage)",
  "DELETE /api/outings/:outingId/messages/:messageId": "features/chat/data/datasources/outing_chat_remote_datasource.dart (deleteMessage)",
  "PUT /api/outings/:id/arrivals/self": "features/outings/data/datasources/outing_arrivals_remote_datasource.dart (recordSelf)",
};
const api = routeInventory.filter(route => route.path.startsWith("/api/"));
const contracts = process.argv.includes("--contracts");
type Schema = { $ref?: string; properties?: Record<string, Schema>; type?: string; items?: Schema };
type Content = Record<string, { schema?: Schema }>;
type Operation = {
  operationId?: string;
  summary?: string;
  security?: Record<string, unknown>[];
  parameters?: { name?: string; in?: string; required?: boolean; $ref?: string }[];
  requestBody?: { $ref?: string; content?: Content };
  responses?: Record<string, { $ref?: string; description?: string; content?: Content }>;
};
const openApi = swaggerSpec as {
  paths?: Record<string, Record<string, Operation>>;
  security?: Operation["security"];
};
const cell = (text: string) => text.replaceAll("|", "\\|").replace(/\s+/g, " ").trim();
const refName = (ref?: string) => ref?.split("/").at(-1);
function schemaLabel(schema?: Schema): string {
  if (schema?.$ref) return refName(schema.$ref) ?? "schema";
  if (schema?.properties) return Object.keys(schema.properties).join(", ");
  if (schema?.items) return `${schemaLabel(schema.items)}[]`;
  return schema?.type ?? "schema";
}
function contentLabel(content?: Content) {
  return Object.entries(content ?? {}).map(([mime, entry]) =>
    `${mime === "application/json" ? "JSON" : mime} (${schemaLabel(entry.schema)})`).join(", ");
}
const featureSurfaces: [RegExp, string][] = [
  [/\/api\/auth\/recovery\//, "PasswordRecoveryProvider, password_recoveries and recovery limits"],
  [/\/api\/auth\//, "AuthProvider and account screens, users"],
  [/\/api\/users\/.*(?:fcm-token|notification-preferences)/, "Settings or FCM provider, notification preferences and token registrations"],
  [/\/api\/users\/.*(?:location|privacy|transport)/, "Saved Locations, Privacy or Transportation provider, user location and consent tables"],
  [/\/api\/users\/.*saved-places/, "Discover bookmarks, saved_places and public places"],
  [/\/api\/users\/.*saved-outings/, "SavedOutingsProvider, saved_outings and outing roster"],
  [/\/api\/users\//, "Auth and Settings or directory picker, users and media_assets"],
  [/\/api\/places\/.*(?:reviews|review-blocks|review-reports)/, "ReviewsProvider and place detail, reviews, blocks, reports and rating statistics"],
  [/\/api\/places\/(?:version|changes)/, "PlaceCatalogProvider and SQLite, catalog_state and catalog_changes"],
  [/\/api\/places\/(?:brands|geography|categories|vibes)/, "PlaceCatalogProvider and Discover, V2 geography, brands, taxonomy and approved assets"],
  [/\/api\/places(?:\/|$)/, "Discover and Home or curator tooling, discoverable_places and catalog relations"],
  [/\/api\/outings\/.*(?:messages|chat)/, "OutingChatProvider, chat_messages, chat_reads and outing_participants"],
  [/\/api\/outings\/.*(?:arrivals|attendance)/, "Outing details and arrival services, outing_attendance and outing_arrivals"],
  [/\/api\/outings\/.*(?:vot|tie-break)/, "Outing details and voting, scoped rounds, options and ballots"],
  [/\/api\/.*(?:smart-meetup|quick-meetup|route-preview)/, "Meetup or Route Preview provider, versioned sessions, routing inputs and authorized results"],
  [/\/api\/outings\/.*draft/, "Outing creation and drafts, outing_drafts and child tables"],
  [/\/api\/outings(?:\/|$)/, "OutingsProvider, outings, participants and venue snapshots"],
  [/\/api\/groups(?:\/|$)/, "GroupsProvider, groups, members and group invitations"],
  [/\/api\/invitations(?:\/|$)/, "InvitationsProvider, group invitations and outing participants"],
  [/\/api\/notifications(?:\/|$)/, "NotificationsProvider and Inbox, notifications"],
  [/\/api\/media(?:\/|$)/, "Media uploader/resolver, media_assets and linked entity access"],
];
function contractCell(method: string, route: string) {
  const template = route.replace(/:(\w+)/g, "{$1}");
  const operation = openApi.paths?.[template]?.[method.toLowerCase()];
  if (!operation) return ["Undocumented", "—", "—", "—", "BLOCKED (OpenAPI)"].join(" | ");
  const requirements = operation.security ?? openApi.security ?? [];
  const schemes = [...new Set(requirements.flatMap(item => Object.keys(item)))];
  const anonymous = requirements.some(item => Object.keys(item).length === 0);
  const auth = schemes.length ? `${schemes.join(", ")}${anonymous ? " (optional)" : ""}` : "Public per OpenAPI";
  const params = operation.parameters?.map(param => refName(param.$ref) ??
    `${param.in} ${param.name}${param.required ? " (required)" : ""}`) ?? [];
  const request = [
    ...params, refName(operation.requestBody?.$ref) ?? contentLabel(operation.requestBody?.content),
  ].filter(Boolean).join(", ");
  const responses = Object.entries(operation.responses ?? {});
  const describeStatus = ([code, doc]: (typeof responses)[number]) => [
    code, refName(doc.$ref) ?? contentLabel(doc.content), doc.description,
  ].filter(Boolean).join(" ");
  const success = responses.filter(([code]) => /^2/.test(code)).map(describeStatus).join("<br>");
  const failure = responses.filter(([code]) => !/^2/.test(code)).map(describeStatus).join("<br>");
  return [auth, request || "—",
    success || operation.summary || "—", failure || "—",
    `PARTIALLY VERIFIED (OpenAPI \`${operation.operationId ?? template}\`)`].map(cell).join(" | ");
}
const lines = [
  contracts ? "# Database V2 API integration coverage" : "# API route and Flutter consumer inventory", "",
  `The Express router registers ${api.length} API operations in this configuration. Swagger documents ${swaggerCoverage.documentedApiRoutes}. Development mock-storage helpers are intentionally absent from Swagger.`, "",
  `Regenerate with \`pnpm audit:routes${contracts ? " --contracts" : ""}\` from \`backend\`. Direct matches show the library-relative Flutter file and line. Indirect path references require call-site review. A missing Flutter match leaves the operation available to Swagger, administrative tools, external clients and older releases.`, "",
  ...(contracts
    ? ["The status in this inventory reflects static route and contract evidence. See the [verification report](FLUTTER_DATABASE_V2_VERIFICATION.md) for executed cases and the [database coverage matrix](../database-v2/flutter-data-coverage.md) for model, repository, provider and screen associations.", ""]
    : []),
  contracts
    ? "| Method | API route | Flutter adapter or source gap | Provider, screen and V2 data | Authentication | Request | Expected success | Expected failure | Verification |"
    : "| Method | API route | Flutter consumer evidence |",
  contracts ? "| --- | --- | --- | --- | --- | --- | --- | --- | --- |" : "| --- | --- | --- |",
];
for (const { method, path } of api.sort((a, b) => a.path.localeCompare(b.path) || a.method.localeCompare(b.method))) {
  if (contracts && swaggerCoverage.optionalUndocumented.includes(`${method} ${path}`)) continue;
  const direct = transactions.filter(row => row.verb === method && shape(row.path) === shape(path));
  const indirect = references.filter(row => shape(row.path) === shape(path));
  const consumer = direct.length ? [...new Set(direct.map(row => row.consumer))].join("<br>")
    : manual[`${method} ${path}`] ?? (indirect.length ? `Indirect path reference in ${[...new Set(indirect.map(row => row.consumer.split(":")[0]))].join(", ")}`
      : path.includes("/mock-") ? "Development storage adapter via returned URL" : "No static Flutter consumer located");
  const base = `| ${method} | \`${path}\` | ${consumer} |`;
  const feature = featureSurfaces.find(([pattern]) => pattern.test(path))?.[1] ?? "API implementation and DTO references";
  lines.push(contracts ? `${base} ${feature} | ${contractCell(method, path)} |` : base);
}
lines.push("", "HTTP infrastructure routes", "",
  "| Surface | Consumer |", "| --- | --- |",
  "| GET `/`, `/health`, `/health/live`, `/health/ready` | Hosting probes and operator checks |",
  "| GET `/health/dependencies`, `/metrics` | Authenticated operator and Prometheus |",
  "| GET `/api-docs/openapi.json`, Swagger UI | Developer tooling and contract suite |",
  "| POST `/monitoring/mobile` | Optional Flutter MobileTelemetry batches |",
  "| `/socket.io` | Shared Flutter OutingChatSocketClient |",
);
process.stdout.write(lines.join("\n") + "\n");
