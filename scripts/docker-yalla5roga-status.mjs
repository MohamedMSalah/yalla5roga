const infrastructureProbe = `
  const response = await fetch('http://127.0.0.1:3000/health/infrastructure', {
    signal: AbortSignal.timeout(10000),
  });
  if (response.status === 200 || response.status === 503) console.log(JSON.stringify(await response.json()));
`;

const text = value => typeof value === "string" && /^[\w .:+-]{1,100}$/.test(value) ? value : "unknown";
const ms = value => Number.isFinite(value) && value >= 0 ? `, ${Math.round(value)} ms` : "";
const startup = value => Number.isFinite(value) && value >= 0 ? `, started in ${(value / 1000).toFixed(3)} s` : "";

function parse(result) {
  try { return JSON.parse(result.stdout); } catch { return undefined; }
}

async function endpoint(base, path, type) {
  if (!base) return {};
  try {
    const response = await fetch(base + path, { signal: AbortSignal.timeout(5000) });
    if (!response.ok) return { code: response.status };
    const body = type === "json" ? await response.json() : await response.text();
    return { code: response.status, body };
  } catch { return {}; }
}

function migrationDetail(migrations) {
  if (!migrations) return "Run logs and check database health.";
  if (migrations.status === "ready") return "Image migration history matches the configured database.";
  const names = ["pending", "failed", "unexpected"].flatMap(kind => {
    const entries = migrations[kind];
    return Array.isArray(entries) && entries.length ? [`${kind} ${entries.map(text).join(", ")}`] : [];
  });
  return `${names.join(". ") || text(migrations.status)}. Check the configured database and follow the migration runbook.`;
}

export async function inspectServices(container, exec) {
  const ports = container?.ports?.["3000/tcp"] ?? [];
  const published = ports.find(port => port.HostIp === "127.0.0.1" && /^\d+$/.test(port.HostPort));
  const base = published ? `http://127.0.0.1:${published.HostPort}` : undefined;
  const running = container?.state?.Running && !container.state.Restarting;
  const dockerHealth = container?.state?.Health?.Status;
  const inspect = args => running ? parse(exec(container.id, args, 14_000)) : undefined;
  const local = inspect(["node", "/opt/yalla/health.mjs", "status"]);
  const infra = inspect(["node", "--input-type=module", "--eval", infrastructureProbe]);
  const graph = inspect(["python3", "/opt/yalla/valhalla-graph.py", "current"]);
  const checks = infra?.checks ?? {};
  const [live, ready, ui, spec] = await Promise.all([
    endpoint(base, "/health/live", "json"), endpoint(base, "/health/ready", "json"),
    endpoint(base, "/api-docs/", "text"), endpoint(base, "/api-docs/openapi.json", "json"),
  ]);
  const paths = spec.body?.paths;
  const smartContracts = Boolean(
    paths?.["/api/smart-meetups/filter-options"]?.get?.responses?.[401] &&
    paths?.["/api/smart-meetups/{sessionId}/results"]?.get?.responses?.[200] &&
    paths?.["/api/smart-meetups/{sessionId}/recommendations/{placeId}/transportation"]?.get?.responses?.[200] &&
    paths?.["/api/routing/capabilities"]?.get?.responses?.[200],
  );
  const swagger = ui.code === 200 && /swagger[-\s]ui/i.test(ui.body) && typeof spec.body?.openapi === "string";
  const backend = local?.backend?.ok === true && live.body?.status === "live" && ready.body?.status === "ready";
  const graphOk = checks.egyptGraph?.status === "ready" && Boolean(graph?.active && graph.manifest?.release === graph.active);
  const postgres = checks.neon?.status === "postgresql";
  const databasePort = Number.isInteger(checks.neon?.port) ? ` on port ${checks.neon.port}/tcp` : "";
  const rows = [
    { service: "Docker Container", ok: Boolean(running && dockerHealth === "healthy"), detail: container
      ? `${text(container.state.Status)}, health ${text(dockerHealth)}${base ? `, ${base}` : ""}${running && dockerHealth === "healthy" ? "" : ". Inspect the combined logs."}`
      : "Container is missing. Run pnpm docker:yalla5roga:start." },
    { service: "Backend", ok: backend, detail: backend
      ? `${base} (container 3000/tcp)${startup(infra?.startupMs ?? local?.startup?.backendMs)}`
      : `Internal liveness ${local?.backend?.ok ? "ready" : "unavailable"}, published liveness ${live.code ?? "unavailable"}, readiness ${ready.code ?? "unavailable"}. Check logs for startup errors and verify the port binding.` },
    { service: "Prisma", ok: checks.prisma?.status === "ready", detail: checks.prisma?.status === "ready"
      ? `Read-only database probe passed${ms(checks.prisma.latencyMs)}.` : "Read-only database probe unavailable. Check backend startup and DATABASE_URL." },
    { service: "Neon PostgreSQL", ok: checks.neon?.status === "ready" || postgres, detail: checks.neon?.status === "ready"
      ? `Neon query succeeded${databasePort}${ms(checks.neon.latencyMs)}.`
      : postgres ? `Configured PostgreSQL query succeeded${databasePort}${ms(checks.neon.latencyMs)}.`
        : `Database unavailable${databasePort}. Check reachability and the configured DATABASE_URL.` },
    { service: "Prisma migrations", ok: checks.migrations?.status === "ready", detail: migrationDetail(checks.migrations) },
    { service: "Valhalla", ok: local?.valhalla?.ok === true, detail: local?.valhalla?.ok === true
      ? `Private container port 8002/tcp${startup(local?.startup?.valhallaMs)}${ms(local.valhalla.elapsedMs)}.`
      : "Private port 8002/tcp is unavailable. Check Valhalla startup and the mounted Egypt graph in the combined logs." },
    { service: "Egypt Routing Graph", ok: graphOk, detail: graphOk
      ? `Release ${text(graph.active)}, manifest validated and Cairo–Giza route succeeded.` : "Active release manifest or Cairo–Giza route verification failed. Check GRAPH_VOLUME and the graph release." },
    { service: "Backend-to-Valhalla", ok: checks.backendToValhalla?.status === "ready", detail: checks.backendToValhalla?.status === "ready"
      ? `Backend queried Valhalla on private port 8002${ms(checks.backendToValhalla.latencyMs)}.` : "Backend routing provider could not reach a usable Valhalla graph. Inspect the private Valhalla URL and logs." },
    { service: "Swagger", ok: swagger, detail: swagger
      ? `${base}/api-docs/ and OpenAPI JSON responded.` : `Swagger UI ${ui.code ?? "unavailable"}, OpenAPI ${spec.code ?? "unavailable"}. Check the published port and device deployment profile.` },
    { service: "Smart Meetup", ok: smartContracts && checks.smartMeetup?.status === "ready", detail:
      `Live OpenAPI contracts ${smartContracts ? "present" : "unavailable"}. Routed matrix ${checks.smartMeetup?.matrix ? "passed" : "unavailable"}.` },
  ];
  const ok = rows.every(row => row.ok);
  const migrationBlocked = ["pending", "failed", "diverged"].includes(checks.migrations?.status);
  const blocked = migrationBlocked && rows.every(row => row.ok || row.service === "Prisma migrations");
  return { rows, ok, blocked };
}

export function printStatus(status) {
  for (const { service, ok, detail } of status.rows) {
    console.log(`${ok ? "PASS" : "FAIL"}  ${service.padEnd(24)} ${detail}`);
  }
}
