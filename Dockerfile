FROM node:20-alpine AS builder
WORKDIR /app
COPY app/package.json app/package-lock.json ./
RUN npm ci
COPY app/ ./
RUN npm run build
RUN npm prune --omit=dev

FROM node:20-alpine AS runner
WORKDIR /app
ENV NODE_ENV=production
COPY --from=builder /app/package.json ./package.json
COPY --from=builder /app/next.config.mjs ./next.config.mjs
COPY --from=builder /app/.next ./.next
COPY --from=builder /app/node_modules ./node_modules
# Static assets (PWA manifest icons, service worker) served from /public.
COPY --from=builder /app/public ./public
# Scripts + their lib helpers + SQL, needed for the on-boot migration (prestart)
# and for the maintenance commands (npm run embed / ingest / ingest:community).
COPY --from=builder /app/scripts ./scripts
COPY --from=builder /app/lib ./lib
COPY db ./db

EXPOSE 3000
# `npm start` runs the prestart hook (scripts/migrate.mjs) first, which brings the
# database up to date from db/deploy_all.sql, then starts Next.
CMD ["npm", "start"]
