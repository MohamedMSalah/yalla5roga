ARG APP_MODULES=production-modules
ARG APP_NODE=yalla5roga-node
ARG APP_JS=yalla5roga-build
ARG NODE_IMAGE=node:24-bookworm-slim@sha256:115c0283a4266dd3efe6c0cd3841738842d8fd66fb8b4fd2eebbaee2ff7d27b8
ARG VALHALLA_IMAGE=ghcr.io/valhalla/valhalla:3.9.3@sha256:cf618ccafdead96829282acc81a70aa00947c2f28ddcf118f0194acf2fbc7e9d

FROM ${NODE_IMAGE} AS yalla5roga-node
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates openssl \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app/backend

FROM yalla5roga-node AS yalla5roga-toolchain
ENV COREPACK_ENABLE_DOWNLOAD_PROMPT=0
RUN corepack enable pnpm
COPY backend/package.json backend/pnpm-lock.yaml backend/pnpm-workspace.yaml ./

FROM yalla5roga-toolchain AS yalla5roga-build-dependencies
ARG TARGETARCH
COPY backend/prisma/schema.prisma ./prisma/schema.prisma
RUN --mount=type=cache,id=yalla5roga-pnpm-${TARGETARCH},target=/var/cache/yalla5roga-pnpm,sharing=locked \
    pnpm install --frozen-lockfile --store-dir /var/cache/yalla5roga-pnpm \
    && node -e 'const fs=require("node:fs"); const path=require("node:path"); const client=path.dirname(require.resolve("@prisma/client")); const generated=path.dirname(require.resolve(".prisma/client/default",{paths:[client]})); fs.cpSync(generated,"/opt/prisma-generated/client",{recursive:true});'

FROM yalla5roga-build-dependencies AS yalla5roga-build
COPY backend/src ./src
COPY backend/tsconfig.json ./
RUN pnpm exec tsc

FROM yalla5roga-toolchain AS yalla5roga-runtime-dependencies
ARG TARGETARCH
RUN --mount=type=cache,id=yalla5roga-pnpm-${TARGETARCH},target=/var/cache/yalla5roga-pnpm,sharing=locked \
    pnpm install --prod --frozen-lockfile --ignore-scripts --store-dir /var/cache/yalla5roga-pnpm
COPY --from=yalla5roga-build-dependencies /opt/prisma-generated ./node_modules/.prisma
RUN node -e 'require("@prisma/client"); require("bcrypt").hashSync("native-smoke",4); require("sharp")({create:{width:1,height:1,channels:4,background:"#000000"}}).png().toBuffer().catch(error=>{console.error(error.message);process.exitCode=1;});'

FROM yalla5roga-build-dependencies AS migration
ARG VERSION=local
ARG REVISION=unknown
LABEL org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.revision="${REVISION}" \
      org.opencontainers.image.title="Yalla 5roga migration runner"
COPY backend/licenses ./licenses
COPY backend/prisma/migrations ./prisma/migrations
ENV PRISMA_HIDE_UPDATE_MESSAGE=true
USER node
ENTRYPOINT ["node", "node_modules/prisma/build/index.js"]
CMD ["migrate", "status"]

FROM yalla5roga-runtime-dependencies AS runtime
ARG VERSION=local
ARG REVISION=unknown
LABEL org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.revision="${REVISION}" \
      org.opencontainers.image.title="Yalla 5roga backend"
COPY --from=yalla5roga-build /app/backend/dist ./dist
COPY backend/licenses ./licenses
COPY scripts/environment.mjs scripts/production-environment.mjs /app/scripts/
ENV NODE_ENV=production HOST=0.0.0.0 PORT=3000
USER node
EXPOSE 3000
HEALTHCHECK --interval=30s --timeout=4s CMD node -e 'fetch("http://127.0.0.1:"+process.env.PORT+"/health/live",{signal:AbortSignal.timeout(3000)}).then(x=>process.exit(x.ok?0:1),()=>process.exit(1))'
CMD ["node", "--import", "../scripts/production-environment.mjs", "dist/server.js"]

FROM yalla5roga-runtime-dependencies AS production-modules
COPY scripts/container/prune-build-peers.cjs /tmp/
RUN YALLA_BUILD_STAGE=runtime node /tmp/prune-build-peers.cjs

FROM ${VALHALLA_IMAGE} AS router
FROM ubuntu:24.04@sha256:b70dd3c4c01054b2d52f59986b17a9b070612a0a8eee1bc8a8dde885bd120e18 AS yalla5roga-routing-runtime
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates libatomic1 openssl python3 \
       libgeotiff5 libcurl4t64 libczmq4 libprotobuf-lite32t64 libsqlite3-0 \
    && rm -rf /var/lib/apt/lists/*
COPY --from=router /usr/local/bin/valhalla_service /usr/local/bin/valhalla_build_config /usr/local/bin/
COPY --from=router /usr/local/lib/libprime_server.so.* /usr/local/lib/
COPY --from=yalla5roga-node /usr/local/bin/node /usr/local/bin/node
COPY --from=yalla5roga-node /usr/local/LICENSE /usr/local/share/doc/node/LICENSE
RUN ldconfig && node --version && valhalla_service --version && valhalla_build_config >/dev/null

FROM yalla5roga-routing-runtime AS yalla5roga-unified
ARG VERSION=local
ARG REVISION=unknown
LABEL org.opencontainers.image.title="Yalla 5roga" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.revision="${REVISION}" \
      io.yalla5roga.image="unified"
WORKDIR /app/backend
COPY --from=production-modules /app/backend/node_modules ./node_modules
COPY backend/package.json ./
COPY backend/licenses ./licenses
COPY backend/prisma/migrations ./prisma/migrations
COPY scripts/environment.mjs /app/scripts/
COPY backend/scripts/valhalla-graph.py scripts/container/*.mjs /opt/yalla/
COPY --from=yalla5roga-build /app/backend/dist ./dist
ENV NODE_ENV=production HOST=0.0.0.0 PORT=3000 HOME=/tmp PYTHONDONTWRITEBYTECODE=1
USER 1000:1000
RUN node -e 'const {PrismaClient}=require("@prisma/client"); new PrismaClient(); require("bcrypt").hashSync("native-smoke",4); require("sharp")({create:{width:1,height:1,channels:4,background:"#000000"}}).png().toBuffer().catch(error=>{console.error(error.message);process.exitCode=1;});'
# Keep security fixes for packages inherited from the pinned Ubuntu rootfs.
USER root
RUN apt-get update \
    && apt-get install -y --no-install-recommends --only-upgrade login passwd \
    && rm -rf /var/lib/apt/lists/*
USER 1000:1000
EXPOSE 3000
STOPSIGNAL SIGTERM
HEALTHCHECK --interval=15s --timeout=5s --start-period=45s CMD ["node", "/opt/yalla/health.mjs"]
ENTRYPOINT ["node", "/opt/yalla/supervise.mjs"]
CMD []

# Production uses only the backend. The supervised target above is for device development.
FROM scratch AS local-js
COPY backend/dist /app/backend/dist
FROM ${APP_MODULES} AS native-modules
COPY scripts/container/slim-runtime.cjs /tmp/
RUN YALLA_BUILD_STAGE=backend node /tmp/slim-runtime.cjs
FROM ${APP_NODE} AS node-binary
FROM ${APP_JS} AS compiled
FROM ubuntu:24.04@sha256:b70dd3c4c01054b2d52f59986b17a9b070612a0a8eee1bc8a8dde885bd120e18 AS vps-base
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates openssl libatomic1 login passwd \
    && rm -rf /var/lib/apt/lists/*
FROM vps-base AS backend
ARG REVISION=local
ARG TARGETARCH
LABEL io.yalla5roga.image="backend" org.opencontainers.image.revision="${REVISION}"
WORKDIR /app/backend
COPY --from=node-binary /usr/local/bin/node /usr/local/bin/node
ARG NODE_LICENSE=/usr/local/LICENSE
COPY --from=node-binary ${NODE_LICENSE} /usr/local/share/doc/node/LICENSE
COPY --from=native-modules /app/backend/node_modules ./node_modules
COPY backend/package.json ./
COPY backend/licenses ./licenses
COPY backend/prisma/migrations ./prisma/migrations
COPY scripts/environment.mjs /app/scripts/
COPY scripts/container/backend-environment.mjs scripts/container/health.mjs /opt/yalla/
COPY --from=compiled /app/backend/dist ./dist
ENV NODE_ENV=production HOST=0.0.0.0 PORT=3000 HOME=/tmp YALLA_WORKER_LOCK=1 YALLA5ROGA_DOCKER_HEALTH=1
USER 1000:1000
RUN case "$TARGETARCH" in amd64|arm64) ;; *) exit 1 ;; esac && flock --version && node -e 'const {PrismaClient}=require("@prisma/client"); new PrismaClient(); require("bcrypt").hashSync("native-smoke",4); require("sharp")({create:{width:1,height:1,channels:4,background:"#000000"}}).png().toBuffer().catch(()=>process.exit(1))'
EXPOSE 3000
STOPSIGNAL SIGTERM
HEALTHCHECK --interval=20s --timeout=12s --start-period=150s CMD ["node","/opt/yalla/health.mjs","ready"]
ENTRYPOINT ["node","--import","/opt/yalla/backend-environment.mjs","dist/server.js"]
