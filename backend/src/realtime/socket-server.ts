import { increment } from "../monitoring/metrics.js";
import { workloads } from "../middleware/workload.js";
import { observeSocketAck, watchSocketServer } from "../monitoring/socket.js";
import type { Server as HttpServer } from "node:http";
import { Server } from "socket.io";
import { bindChatEmitter } from "./chat-emitter.js";
import { registerChatGateway } from "./chat.gateway.js";
import { registerGroupGateway } from "./group.gateway.js";
import { authenticateSocket } from "./socket-auth.js";
import { userRealtimeRoom } from "./rooms.js";
import { corsOrigin, isAllowedOrigin } from "../config/cors.js";
import { reconcileDataChanges } from "./data-changes.js";
import { isDeletedAccount } from "../services/users/account-deletion-access.js";
import { SmartMeetupRealtimeService } from "../services/meetups/smart-meetup-realtime.service.js";

/**
 * Attaches Socket.IO to the existing HTTP server (same port as Express).
 *
 * Hosting note: designed for a single long-lived Node process (current
 * architecture). No Redis adapter — multi-instance sticky sessions would
 * require a later ADR. Serverless/request-scoped hosts that cannot keep
 * persistent WebSocket connections are incompatible without a different
 * topology.
 */
export function eventBudget() {
  let reset = 0;
  let packets = 0;
  let joins = 0;
  let reconciles = 0;
  let typing = 0;
  let recording = 0;
  let sendVoice = 0;
  let deliveredAck = 0;
  let readAck = 0;
  return (event: unknown, now = Date.now()) => {
    if (now >= reset) {
      reset = now + 10_000;
      packets = joins = reconciles = typing = recording = sendVoice = deliveredAck = readAck = 0;
    }
    if (++packets > 120 || typeof event !== "string") return false;
    if (event === "data:reconcile") return ++reconciles <= 15;
    if (event === "outing:typing") return ++typing <= 20;
    if (event === "outing:recording") return ++recording <= 20;
    if (event === "outing:send_voice") return ++sendVoice <= 15;
    if (event === "outing:message_delivered") return ++deliveredAck <= 40;
    if (event === "outing:message_read") return ++readAck <= 40;
    if (event.endsWith(":join") || event.endsWith(":subscribe")) return ++joins <= 40;
    return true;
  };
}

export function attachRealtime(httpServer: HttpServer, sessionRecheckMs?: number): Server {
  const io = new Server(httpServer, {
    path: "/socket.io",
    maxHttpBufferSize: 64 * 1024,
    connectTimeout: 15_000,
    allowRequest: (request, callback) => callback(null, isAllowedOrigin(request.headers.origin)),
    cors: {
      origin: corsOrigin,
      credentials: true,
      allowedHeaders: ["X-Firebase-AppCheck", "Authorization", "Content-Type", "Accept"],
    },
    // Prefer websocket; polling still allowed for environments that need it.
    transports: ["websocket", "polling"],
  });

  io.use((socket, next) => {
    void authenticateSocket(socket, error => {
      if (error) increment("socket_auth_failures_total");
      next(error);
    }, sessionRecheckMs);
  });

  io.on("connection", socket => {
    const allow = eventBudget();
    socket.use(([event, ...args], next) => {
      if (allow(event) && !workloads.retry("socket", socket.data.uid)) return next();
      increment("socket_rate_limited_total");
      const ack = args.at(-1);
      if (typeof ack === "function") ack({ ok: false, error: "RATE_LIMITED" });
    });
  });
  watchSocketServer(io);
  registerChatGateway(io);
  registerGroupGateway(io);
  new SmartMeetupRealtimeService().register(io);
  bindChatEmitter(io);

  io.on("connection", (socket) => {
    if (isDeletedAccount(socket.data.uid)) {
      socket.disconnect(true);
      return;
    }
    void socket.join(userRealtimeRoom(socket.data.uid));
    socket.on("data:reconcile", (cursor: unknown, ack: unknown) => {
      observeSocketAck("data:reconcile", ack)?.(reconcileDataChanges(socket.data.uid, cursor));
    });
  });

  return io;
}
