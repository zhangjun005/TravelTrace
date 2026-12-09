# TravelTrace 项目上下文

TravelTrace 是旅行代理数据库综合实验，也作为校招和实习求职的全栈项目。文档入口见 [文档导航](docs/README.md)，业务范围与角色见 [需求设计](docs/requirements/README.md)，压测设计见 [性能与压测](docs/performance/test-plan.md)，技术选型见 [techSelection.md](techSelection.md)。

- 后端使用 Go 1.25+ 和 Gin，前端规划使用 Vue 3、TypeScript、Vite 和 Arco Design。地图覆盖湖北全省，底图自托管，站内预览与压测均使用本地地图资源。
- 技术方案列出了 Redis、JWT 和 RBAC，并规划使用 Docker Compose 编排服务器服务，本地按需运行地图服务。
- 数据库采用 PostgreSQL 16，访问层使用 pgx 与 sqlc，迁移使用 golang-migrate，细节见 [数据库设计](docs/database/README.md)；消息队列、RBAC 实现和压测工具仍有备选项。

## 代码变更 RFC

每次代码变更新建一份 `docs/rfc/YYYYMMDD-HHmm-简短主题.md`，与对应代码一并提交。涉及多个文件的一次变更共用一份 RFC。

RFC 按以下顺序填写，每项一行。原因和方案各用一句话，禁止扩展为长篇说明。

```markdown
- 时间 YYYY-MM-DD HH:mm ±HH:mm
- 署名 修改人
- 修改位置 仓库相对路径及相关模块
- 原因 为什么需要这次改动
- 方案 这次改动怎么做
```

## 开发与测试

开发、测试及已授权部署任务使用项目技能 [traveltrace-development](.agents/skills/traveltrace-development/SKILL.md)，详细流程见 [开发与测试](docs/development/README.md)。本地不部署数据库容器，默认 Go 测试隔离外部依赖，真实数据库验证按需通过 SSH 隧道连接服务器测试数据库。服务器关机保留磁盘数据，压测使用脚本重建标准数据基线。未完成的依赖验证登记到 [验证记录](docs/development/verification.md)，通过前不标记切片完成；交付时说明实际检查结果和待验证项。
