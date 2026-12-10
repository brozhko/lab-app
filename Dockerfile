FROM node:20-alpine

WORKDIR /app

COPY package*.json ./
RUN npm ci --omit=dev

COPY . .

ARG APP_VERSION=local
ENV APP_VERSION=$APP_VERSION

USER node
EXPOSE 3000

CMD ["node", "index.js"]
