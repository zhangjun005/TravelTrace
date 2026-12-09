# TravelTrace

旅游咨询与行程安排全栈项目，使用 Go / Gin 与 Vue 3 / TypeScript / Vite。

## 本地启动

需要 Go 1.25+、Node.js 22.12+ 和 npm。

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

## 数据库

本地不部署数据库容器。需要 PostgreSQL 时通过 SSH 隧道访问服务器测试库，并把连接串写入 DATABASE_URL；仓库只保存占位配置。

```powershell
cd apps/api
$env:DATABASE_URL = "postgres://用户:口令@127.0.0.1:5432/数据库?sslmode=disable"
go run ./cmd/migrate -direction up
$env:TT_ADMIN_PHONE = "13800000000"
$env:TT_ADMIN_PASSWORD = "至少八位口令"
go run ./cmd/seed
```

迁移文件在 apps/api/migrations，种子在 apps/api/seeds，生成查询在 apps/api/internal/store。迁移与种子尚未在真实数据库验证，登记见 [验证记录](docs/development/verification.md)。真实库就绪后可用集成测试代替手工断言：

```powershell
$env:TT_TEST_DATABASE_URL = "postgres://用户:口令@127.0.0.1:5432/测试库?sslmode=disable"
go test -count=1 -tags=integration ./...
```

## 检查

后端在 apps/api 执行 go vet ./...、go test ./... 和 go build ./...。前端在 apps/web 执行 npm run typecheck、npm run build。

当前健康检查、进程内 HTTP 测试和迁移/种子相关单元测试可直接本地运行，真实数据库行为在服务器测试库验证。

## 目录与文档

- apps/api 和 apps/web 保存前后端工程。
- contracts 保存 OpenAPI 契约，deploy 保存部署配置，data 保存运行数据。
- [项目结构](docs/architecture/project-structure.md)
- [开发与测试流程](docs/development/README.md)
- [文档导航](docs/README.md)
- [需求设计](docs/requirements/README.md)
- [地图部署](docs/map/deployment.md)

已有根目录 compose.yaml 用于地图服务。完整应用的服务器部署将在后续接入。
