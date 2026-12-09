# Vue 前端镜像：构建静态资源后由 Nginx 提供，并代理 /api 到后端
# 构建上下文为仓库根目录，构建命令见 deploy/compose/app.yaml。
FROM node:22-alpine AS build

WORKDIR /src

COPY apps/web/package.json apps/web/package-lock.json ./apps/web/
RUN cd apps/web && npm ci

COPY apps/web ./apps/web
RUN cd apps/web && npm run build

FROM nginx:1.27-alpine

COPY deploy/web/nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /src/apps/web/dist /usr/share/nginx/html

EXPOSE 80
