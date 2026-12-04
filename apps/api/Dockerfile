FROM node:22-bookworm-slim

WORKDIR /app

# Prisma needs the schema datasource variable during client generation; no DB connection is made here.
ENV DATABASE_URL=postgresql://build:build@127.0.0.1:5432/winna

COPY package*.json ./
RUN npm install --no-audit --no-fund

COPY prisma ./prisma
COPY nest-cli.json tsconfig.json tsconfig.build.json ./
COPY src ./src

RUN npx prisma generate && npm run build

ENV NODE_ENV=production
ENV PORT=3000
EXPOSE 3000

# Apply versioned database migrations before accepting API traffic.
CMD ["sh", "-c", "npx prisma migrate deploy && node dist/main.js"]
