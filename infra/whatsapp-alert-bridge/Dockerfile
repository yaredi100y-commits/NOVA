FROM node:22-alpine
ENV NODE_ENV=production
WORKDIR /app
COPY server.js ./server.js
USER node
EXPOSE 8090
CMD ["node", "server.js"]
