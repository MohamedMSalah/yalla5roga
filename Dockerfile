ARG NODE_IMAGE=node:24-bookworm-slim@sha256:115c0283a4266dd3efe6c0cd3841738842d8fd66fb8b4fd2eebbaee2ff7d27b8
FROM ${NODE_IMAGE} AS base
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates openssl \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app/backend

FROM base AS toolchain
RUN npm install --global pnpm@12.6.0 && npm cache clean --force
COPY backend/package.json backend/pnpm-lock.yaml backend/pnpm-workspace.yaml ./

FROM toolchain AS build-dependencies
COPY backend/prisma ./prisma
RUN pnpm install --frozen-lockfile

FROM build-dependencies AS build
COPY backend/src ./src
COPY backend/tsconfig.json ./
RUN pnpm build \
    && node -e 'const fs=require("node:fs"); const path=require("node:path"); const client=path.dirname(require.resolve("@prisma/client")); const generated=path.dirname(require.resolve(".prisma/client/default",{paths:[client]})); fs.cpSync(generated,"/opt/prisma-generated/client",{recursive:true});'

FROM toolchain AS runtime-dependencies
RUN pnpm install --prod --frozen-lockfile --ignore-scripts
COPY --from=build /opt/prisma-generated ./node_modules/.prisma
RUN node -e 'require("@prisma/client"); require("bcrypt").hashSync("native-smoke",4); require("sharp")({create:{width:1,height:1,channels:4,background:"#000000"}}).png().toBuffer().catch(error=>{console.error(error.message);process.exitCode=1;});'

FROM build-dependencies AS migration
ARG VERSION=local
ARG REVISION=unknown
LABEL org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.revision="${REVISION}" \
      org.opencontainers.image.title="Yalla 5roga migration runner"
COPY backend/licenses ./licenses
ENV PRISMA_HIDE_UPDATE_MESSAGE=true
USER node
ENTRYPOINT ["node", "node_modules/prisma/build/index.js"]
CMD ["migrate", "status"]

FROM runtime-dependencies AS runtime
ARG VERSION=local
ARG REVISION=unknown
LABEL org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.revision="${REVISION}" \
      org.opencontainers.image.title="Yalla 5roga backend"
COPY --from=build /app/backend/dist ./dist
COPY backend/licenses ./licenses
COPY scripts/environment.mjs scripts/production-environment.mjs /app/scripts/
ENV NODE_ENV=production HOST=0.0.0.0 PORT=3000
USER node
EXPOSE 3000
HEALTHCHECK --interval=30s --timeout=4s CMD node -e 'fetch("http://127.0.0.1:"+process.env.PORT+"/health/live",{signal:AbortSignal.timeout(3000)}).then(x=>process.exit(x.ok?0:1),()=>process.exit(1))'
CMD ["node", "--import", "../scripts/production-environment.mjs", "dist/server.js"]
