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

FROM ${VALHALLA_IMAGE} AS yalla5roga-routing-runtime
USER root
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates libatomic1 openssl \
    && rm -rf /var/lib/apt/lists/*
COPY --from=yalla5roga-node /usr/local/bin/node /usr/local/bin/node
COPY --from=yalla5roga-node /usr/local/LICENSE /usr/local/share/doc/node/LICENSE
RUN node --version && python3 --version && valhalla_build_config >/dev/null

FROM yalla5roga-routing-runtime AS yalla5roga-unified
ARG VERSION=local
ARG REVISION=unknown
LABEL org.opencontainers.image.title="Yalla 5roga" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.revision="${REVISION}" \
      io.yalla5roga.image="unified"
WORKDIR /app/backend
COPY --from=yalla5roga-runtime-dependencies /app/backend/node_modules ./node_modules
COPY backend/package.json ./
COPY backend/licenses ./licenses
COPY backend/prisma/migrations ./prisma/migrations
COPY scripts/environment.mjs /app/scripts/
COPY backend/scripts/valhalla-graph.py deploy/docker/unified/*.mjs /opt/yalla/
COPY --from=yalla5roga-build /app/backend/dist ./dist
ENV HOST=0.0.0.0 PORT=3000 HOME=/tmp
USER 1000:1000
RUN node -e 'const {PrismaClient}=require("@prisma/client"); new PrismaClient(); require("bcrypt").hashSync("native-smoke",4); require("sharp")({create:{width:1,height:1,channels:4,background:"#000000"}}).png().toBuffer().catch(error=>{console.error(error.message);process.exitCode=1;});'
EXPOSE 3000
STOPSIGNAL SIGTERM
HEALTHCHECK --interval=15s --timeout=5s --start-period=45s CMD ["node", "/opt/yalla/health.mjs"]
ENTRYPOINT ["node", "/opt/yalla/supervise.mjs"]
CMD []
