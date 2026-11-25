# 项目结构规划

TravelTrace 采用单仓库、多应用目录结构，前后端放在同一仓库中维护，共享接口契约、部署配置、地图资源说明和压测脚本。

## 规划目录

```text
TravelTrace/
├─ .agents/skills/                  # 项目级技能
├─ apps/
│  ├─ api/                         # Go 后端
│  │  ├─ cmd/server/               # 服务启动入口
│  │  ├─ internal/
│  │  │  ├─ config/
│  │  │  ├─ middleware/
│  │  │  ├─ modules/               # auth、users、organizations、itineraries、accommodations、quotations、map、admin
│  │  │  ├─ repository/
│  │  │  └─ router/
│  │  ├─ migrations/
│  │  ├─ seeds/
│  │  └─ go.mod
│  └─ web/                         # Vue 3 前端
│     ├─ src/
│     │  ├─ layouts/
│     │  ├─ views/
│     │  ├─ modules/
│     │  ├─ components/
│     │  ├─ stores/
│     │  ├─ router/
│     │  ├─ api/
│     │  └─ types/
│     ├─ public/
│     └─ package.json
├─ contracts/
│  └─ openapi.yaml                 # 前后端接口契约
├─ deploy/
│  ├─ compose/
│  ├─ api/
│  ├─ web/
│  └─ maps/
├─ data/
│  ├─ maps/
│  ├─ seeds/
│  └─ generated/
├─ scripts/
│  ├─ seed/
│  └─ loadtest/
├─ tests/
│  ├─ e2e/
│  ├─ load/
│  └─ fixtures/
├─ docs/
│  ├─ requirements/
│  ├─ database/
│  ├─ backend/
│  ├─ frontend/
│  ├─ map/
│  ├─ performance/
│  ├─ data/
│  ├─ architecture/
│  ├─ development/
│  ├─ api/
│  └─ rfc/
├─ .env.example
├─ Makefile
├─ compose.yaml
└─ README.md
```

## 目录约定

- `apps/api` 按业务模块组织后端代码，每个模块集中维护处理器、服务、数据访问、模型和请求响应类型。
- `apps/web` 按业务模块组织页面和状态，使用布局、路由守卫和权限配置区分游客、旅行社、服务供应商与平台管理端。
- `contracts/openapi.yaml` 作为前后端接口基准，记录认证、权限、错误码、分页、地图坐标和路线响应格式。
- `deploy` 保存应用、中间件和地图服务的部署配置，当前地图服务继续放在 `deploy/maps`。
- `data` 保存地图、示例和生成数据，大型运行数据不提交到 Git，并记录来源、版本、校验值和生成命令。
- `docs/requirements` 维护业务需求与阶段计划，地图、性能和数据结构分别放在 `docs/map`、`docs/performance` 和 `docs/data`，架构放在 `docs/architecture`，开发测试流程放在 `docs/development`，执行技能放在 `.agents/skills`。完整入口见 [文档导航](../README.md)。
- 数据库、后端与前端的详细设计分别维护在 `docs/database`、`docs/backend` 和 `docs/frontend`，`docs/data` 汇总数据结构并链接详细设计。

## 服务访问关系

```text
浏览器
  ↓
Nginx
  ├─ 前端静态文件
  ├─ /api/*       → Go API
  ├─ /maps/*      → 本地 PMTiles
  └─ /routing/*   → Valhalla
```

前端通过同源路径访问 API、底图和路线服务。

## 当前状态

仓库已建立 Gin API、Vue 前端、健康检查接口契约及规划目录占位；已有离线地图部署配置和数据目录，业务模块与完整应用的服务器部署待后续实现。

## 初始化顺序

1. 建立 Go API 和 Vue 前端的最小可启动工程。
2. 定义登录、用户、行程和地图接口契约。
3. 建立数据库迁移与基础 RBAC 表。
4. 接入地图点位和本地路线接口。
5. 完成游客端行程页面，再扩展旅行社、服务供应商和平台管理端。
6. 加入造数、压测和监控配置。

## 本地开发与服务器运行

服务器运行完整应用，包括 Nginx、Go API、数据库、Redis、离线地图和路线服务。本地不运行数据库容器，前端和需要调试的 Go API 在本地启动，数据库与 Redis 通过 SSH 本地端口转发访问服务器。服务器使用独立的开发、演示和压测数据库账号或数据库名。

```text
本地 Vue / Go API
        ↓ SSH 隧道
服务器 PostgreSQL / Redis

浏览器
        ↓ HTTPS
服务器 Nginx → Go API → PostgreSQL、Redis、地图服务
```

服务器按需开机后建立隧道，服务器关机时本地仍可执行不依赖外部服务的测试。

## Go 测试层次

Go 的 `testing` 包用于本地小批量测试，不要求启动服务器。单元测试直接测试领域服务、权限判断、报价计算、行程版本校验和坐标转换，使用内存对象或测试替身隔离数据库与网络。

需要验证 SQL、事务和真实数据库行为时，使用集成测试。集成测试通过测试配置连接专用测试数据库，服务器需要开机并建立 SSH 隧道，测试结束后清理测试数据。

HTTP 接口测试可以使用 `httptest` 在进程内启动 Gin 路由，不监听真实端口，也不需要部署完整后端。大规模并发、长时间稳定性和 4 核 8 GB 资源验收保留给服务器上的 k6 或 wrk 压测。

建议测试命令按范围区分：

```text
go test ./...                         # 单元测试与可本地运行的测试
go test -tags=integration ./...       # 服务器测试数据库上的集成测试
k6 run tests/load/scenario.js               # 服务器环境的大规模压测
```

上述命令为后续实现约定，集成测试文件需要添加 integration 构建标签，压测脚本按实际场景创建。图中 PostgreSQL 为示意，关系型数据库选型仍按技术选型文档待定。
