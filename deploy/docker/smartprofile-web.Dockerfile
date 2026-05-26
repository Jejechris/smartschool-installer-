FROM node:22-bookworm-slim AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY index.html vite.config.ts tsconfig.json tsconfig.app.json tsconfig.node.json ./
COPY src ./src
ARG VITE_API_URL=/api
ARG VITE_SMARTPROFILE_URL=http://smartprofile.school.local
ARG VITE_SMARTASSESSMENT_URL=http://smartassessment.school.local
ARG VITE_SMARTEXAM_URL=http://smartexam.school.local
ARG VITE_AUTH_PROVIDER=keycloak
ARG VITE_KEYCLOAK_URL=http://auth.school.local
ARG VITE_KEYCLOAK_REALM=smartschool
ARG VITE_KEYCLOAK_CLIENT_ID=smartprofile-web
ENV VITE_API_URL=$VITE_API_URL
ENV VITE_SMARTPROFILE_URL=$VITE_SMARTPROFILE_URL
ENV VITE_SMARTASSESSMENT_URL=$VITE_SMARTASSESSMENT_URL
ENV VITE_SMARTEXAM_URL=$VITE_SMARTEXAM_URL
ENV VITE_AUTH_PROVIDER=$VITE_AUTH_PROVIDER
ENV VITE_KEYCLOAK_URL=$VITE_KEYCLOAK_URL
ENV VITE_KEYCLOAK_REALM=$VITE_KEYCLOAK_REALM
ENV VITE_KEYCLOAK_CLIENT_ID=$VITE_KEYCLOAK_CLIENT_ID
RUN npm run build

FROM nginx:1.27-alpine AS runtime
COPY deploy/nginx/smartprofile-web.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/dist /usr/share/nginx/html
EXPOSE 80
