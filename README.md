# TravelTrace

旅游咨询与行程安排全栈项目，使用 Go / Gin 与 Vue 3 / TypeScript / Vite。

## 本地启动

需要 Go 1.23+、Node.js 22.12+ 和 npm。

后端在独立终端执行以下命令，默认监听 127.0.0.1:8081。

```powershell
cd apps/api
go mod download
go run ./cmd/server
```

前端在另一个终端执行以下命令，打开 http://127.0.0.1:5173。

```powershell
cd apps/web
npm ci
npm run dev
```

页面可检查 API 连接，开发代理将 /api 转发到后端。前端代理可通过 apps/web/.env.local 中的 API_PROXY_TARGET 调整。后端通过系统环境变量 API_ADDR 修改监听地址，根目录 .env.example 供配置参考。

## 检查

后端在 apps/api 执行 go vet ./...、go test ./... 和 go build ./...。前端在 apps/web 执行 npm run typecheck、npm run build。

当前健康检查和进程内 HTTP 测试可直接本地运行。本地不部署数据库，后续真实依赖通过 SSH 隧道访问服务器。

## 目录与文档

- apps/api 和 apps/web 保存前后端工程。
- contracts 保存 OpenAPI 契约，deploy 保存部署配置，data 保存运行数据。
- [项目结构](docs/architecture/project-structure.md)
- [开发与测试流程](docs/development/README.md)
- [文档导航](docs/README.md)
- [需求设计](docs/requirements/README.md)
- [地图部署](docs/map/deployment.md)

已有根目录 compose.yaml 用于地图服务。完整应用的服务器部署将在后续接入。
