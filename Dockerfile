# Stage 1: Build Frontend
FROM node:18-alpine as frontend-build
WORKDIR /app/frontend

COPY src/frontend/package*.json ./
RUN npm install

COPY src/frontend ./
# Ensure the output directory structure exists for Vite (it outputs to ../backend/public)
RUN mkdir -p ../backend/public

RUN npm run build

# Stage 2: Setup Backend
FROM node:18-alpine
WORKDIR /app

COPY src/backend/package*.json ./
RUN npm install --production

COPY src/backend ./

# Copy built frontend assets from Stage 1 to the backend's public folder
COPY --from=frontend-build /app/backend/public ./public

ENV PORT=8080
EXPOSE 8080

CMD ["npm", "start"]
