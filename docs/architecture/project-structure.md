# 项目结构规划

TravelTrace 采用单仓库、多应用目录结构，前后端放在同一仓库中维护，共享接口契约、部署配置、地图资源说明和压测脚本。

## 规划目录

```text
TravelTrace/
├─ .agents/skills/                  # 项目级技能
├─ apps/
│  ├─ api/                         # Go 后端
│  │  ├─ cmd/
│  │  │  ├─ server/                # 服务启动入口
│  │  │  ├─ migrate/               # 结构迁移命令
│  │  │  └─ seed/                  # 初始化数据与平台首位管理员
│  │  ├─ internal/
│  │  │  ├─ config/
│  │  │  ├─ db/                    # PostgreSQL 连接池
│  │  │  ├─ middleware/
│  │  │  ├─ modules/               # auth、users、organizations、itineraries、accommodations、quotations、map、admin
│  │  │  ├─ repository/
│  │  │  ├─ router/
│  │  │  └─ store/                 # sqlc 生成的查询代码
│  │  ├─ integration/              # 集成测试（integration 构建标签）
│  │  ├─ migrations/               # 结构迁移，只增不改
│  │  ├─ queries/                  # sqlc 查询原文
│  │  ├─ seeds/                    # 幂等初始化数据
│  │  ├─ sqlc.yaml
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
│  ├─ scripts/                     # 服务器初始化脚本
│  ├─ compose/                     # 数据库与应用编排
│  ├─ api/                         # Go API 镜像
│  ├─ web/                         # 前端镜像与 Nginx 配置
│  └─ maps/                        # 离线地图与算路服务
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
│  ├─ deploy/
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

仓库已建立 Gin API、Vue 前端、健康检查接口契约及规划目录占位；已有离线地图部署配置和数据目录。数据库已选定 PostgreSQL 16，P3 首批身份、机构与访问基础已实现迁移、数据层、种子与初始化命令，并通过服务器真实数据库验证；业务模块与完整应用的服务器部署待后续实现。

## 实施顺序与开发流程

需求设计已完成，后续按 [阶段计划](../requirements/design-plan.md) 进入 P3 数据库设计与实现，再围绕业务切片交替推进后端和前端。造数、集成验证和业务验收随切片补齐。

本地运行前端及需要调试的 Go API，数据库与 Redis 通过 SSH 隧道访问服务器；服务器按需启动，磁盘数据保留，正常重启继续使用已有环境。本地地图服务按需要启动。

~~~text
本地 Vue / Go API
        ↓ SSH 隧道
服务器数据库 / Redis

浏览器
        ↓ HTTPS
服务器 Nginx → Go API → 数据库、Redis、地图服务
~~~

变更步骤、测试命令、服务器验证、造数压测和发布规则统一维护在 [开发流程](../development/README.md)，跨次开发的待验证项及结果维护在 [验证记录](../development/verification.md)。
