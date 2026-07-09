FROM node:20-bookworm-slim AS deps

WORKDIR /app

RUN apt-get update \
  && apt-get install -y --no-install-recommends openssl ca-certificates \
  && rm -rf /var/lib/apt/lists/*

COPY package*.json ./
RUN npm ci

FROM deps AS build

COPY . .
RUN npx prisma generate --schema=src/prisma/schema.prisma \
  && npm run build

FROM node:20-bookworm-slim AS runtime

ENV NODE_ENV=production \
  HOST=0.0.0.0 \
  PORT=3000

WORKDIR /app

RUN apt-get update \
  && apt-get install -y --no-install-recommends dumb-init openssl ca-certificates \
  && rm -rf /var/lib/apt/lists/* \
  && groupadd --system --gid 1001 nodejs \
  && useradd --system --uid 1001 --gid nodejs --create-home api

COPY package*.json ./
RUN npm ci --omit=dev --ignore-scripts \
  && mkdir -p node_modules/.bin \
  && npm cache clean --force

COPY --from=deps /app/node_modules/prisma ./node_modules/prisma
COPY --from=deps /app/node_modules/@prisma/engines ./node_modules/@prisma/engines
COPY --from=deps /app/node_modules/.bin/prisma ./node_modules/.bin/prisma
COPY --from=build /app/node_modules/.prisma ./node_modules/.prisma
COPY --from=build /app/dist/api ./dist/api
COPY --from=build /app/src/prisma ./src/prisma

RUN chown -R api:nodejs /app

USER api

EXPOSE 3000

ENTRYPOINT ["dumb-init", "--"]
CMD ["node", "dist/api/main.js"]
