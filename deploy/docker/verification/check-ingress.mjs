import assert from "node:assert/strict";

const endpoint = new URL(process.argv[2]);
const read = async (path, status) => {
  const response = await fetch(new URL(path, endpoint), { signal: AbortSignal.timeout(8000) });
  assert.equal(response.status, status, path);
  return response;
};
await read("/health/live", 200);
await read("/health/ready", 200);
await read("/api-docs/openapi.json", 404);
await read("/metrics", 404);
await read("/health/dependencies", 404);
const route = await read("/api/routing/capabilities", 200).then(response => response.json());
assert.ok(route.data.some(option => option.mode === "CAR" && option.supports_routes));

const polling = await read("/socket.io/?EIO=4&transport=polling", 200).then(response => response.text());
assert.ok(polling.startsWith("0"));
assert.ok(JSON.parse(polling.slice(1)).sid);

const url = new URL("/socket.io/?EIO=4&transport=websocket", endpoint);
url.protocol = "wss:";
const socket = new WebSocket(url);
try {
  await new Promise((resolve, reject) => {
    const deadline = setTimeout(() => reject(new Error("Socket.IO handshake timed out")), 8000);
    socket.addEventListener("error", () => {
      clearTimeout(deadline);
      reject(new Error("WebSocket upgrade failed"));
    }, { once: true });
    socket.addEventListener("message", event => {
      clearTimeout(deadline);
      try {
        assert.ok(event.data.startsWith("0"));
        assert.ok(JSON.parse(event.data.slice(1)).sid);
        resolve();
      } catch (error) {
        reject(error);
      }
    }, { once: true });
  });
} finally {
  socket.close();
}
console.log("Verified TLS, private path rejection, proxied routing capability, Socket.IO polling and WebSocket upgrade");
