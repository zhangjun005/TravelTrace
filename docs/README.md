# 文档导航

| 目录 | 维护内容 | 入口 |
| --- | --- | --- |
| requirements | 业务范围、角色权限、业务流程与设计阶段计划 | [需求设计](requirements/README.md)、[阶段计划](requirements/design-plan.md) |
| map | 地图需求、离线调研与部署接入 | [地图需求](map/requirements.md)、[调研](map/research.md)、[部署](map/deployment.md) |
| performance | 数据规模、负载模型、观测项及后续实测结果 | [压测计划](performance/test-plan.md) |
| database | 概念结构、逻辑表与物理数据库设计 | [数据库设计](database/README.md) |
| backend | 业务模块、接口、权限与数据一致性设计 | [后端设计](backend/README.md) |
| frontend | 角色入口、页面导航与交互设计 | [前端设计](frontend/README.md) |
| data | 核心实体、数据表与关键结构的汇总入口 | [核心数据](data/core-data.md) |
| architecture | 工程结构和运行架构 | [项目结构](architecture/project-structure.md) |
| development | 开发测试流程、环境分工和验证记录 | [开发流程](development/README.md)、[验证记录](development/verification.md) |
| deploy | 服务器初始化、部署回滚步骤与环境记录 | [部署与服务器](deploy/README.md) |
| api | 后续接口使用说明，接口契约维护在 contracts/openapi.yaml | [接口契约](../contracts/openapi.yaml) |
| rfc | 每次代码变更的五行记录 | [RFC 规范](../AGENTS.md) |

## 维护关系

业务需求通过流程与规则编号关联地图、性能和数据设计，各主题文档维护对应内容，其他位置通过链接引用。阶段进度统一记录在需求阶段计划中。

设计按范围与术语、业务需求、数据库、后端、前端的顺序推进。database、backend、frontend 各维护一份设计入口，data/core-data.md 汇总核心实体、表与关键结构并引用详细设计；迁移脚本维护在 apps/api/migrations。仓库根目录 data/ 保存地图和生成数据等运行资源。

RFC 中的修改位置保留提交当时的路径，历史文档位置通过 Git 追踪。

项目技能放在仓库 .agents/skills 中，[开发测试技能](../.agents/skills/traveltrace-development/SKILL.md) 按任务选择检查并引用开发流程。业务需求、数据设计和阶段计划继续在各主题目录维护。
