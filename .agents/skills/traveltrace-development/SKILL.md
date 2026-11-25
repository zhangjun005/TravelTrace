---
name: traveltrace-development
description: 执行 TravelTrace 的代码开发、测试验证和已授权部署工作时使用，按变更范围选择检查并记录验证结果。
---

# TravelTrace 开发与测试

读取仓库根目录 AGENTS.md，以及 [开发与测试流程](../../../docs/development/README.md)。本文链接相对本技能目录，命令工作目录以仓库根目录为基准。

## 执行选择

- 修改前查看 Git 状态，定位关联需求、现有调用入口与接口契约，保留其他未完成工作。
- 代码变更按 AGENTS.md 创建五行 RFC。需求、接口或数据结构发生变化时，同步对应权威文档、contracts/openapi.yaml 或迁移文件。
- 后端修改在 apps/api 执行格式检查、go vet ./...、go test ./... 和 go build ./...；根据并发或性能相关改动选择 race 检查或 benchmark。
- 前端修改在 apps/web 执行 npm run typecheck、npm run build 和相关已有测试。以 package.json 的实际脚本为准。
- 纯文档变更检查内容、路径、链接与差异；其他主题设计按对应文档推进。
- Git 提交说明使用简短、具体的摘要，不写成长段背景或方案说明。

## 依赖与环境

默认 Go 测试使用内存数据或测试替身，HTTP 测试使用 httptest。本地不部署数据库容器，真实依赖验证通过 SSH 隧道连接服务器专用测试数据库。

SQL、事务、迁移或真实依赖相关改动需要集成验证。先检查实际测试与配置，服务器不可用时继续可本地完成的工作，并明确待验证内容。

部署与压测按本次请求的授权范围执行。读取流程中对应章节和现有部署配置，确认目标环境与数据库；压测目标参考 [压测计划](../../../docs/performance/test-plan.md)。

## 交付

检查变更差异及相关 RFC，报告实际执行的检查、结果和待验证项。用户要求提交时，将本次相关文件与 RFC 一并提交并报告提交号。
