# Go API 镜像：编译后使用精简运行镜像
# 构建上下文为仓库根目录，构建命令见 deploy/compose/app.yaml。
FROM golang:1.25-alpine AS build

WORKDIR /src

COPY apps/api/go.mod apps/api/go.sum ./apps/api/
RUN cd apps/api && go mod download

COPY apps/api ./apps/api
RUN cd apps/api && CGO_ENABLED=0 GOOS=linux go build -trimpath -ldflags="-s -w" -o /out/server ./cmd/server

FROM alpine:3.22

RUN apk add --no-cache ca-certificates tzdata \
    && adduser -D -H app

COPY --from=build /out/server /usr/local/bin/server

USER app
EXPOSE 8081

ENTRYPOINT ["server"]
