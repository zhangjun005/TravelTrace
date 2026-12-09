# 验证记录

维护跨次开发的待验证项与实际结果，执行规则见 [开发流程](README.md)。本地检查在交付说明中记录；需要后续集成验证、业务验收或部署压测的项目在此登记，执行后更新原条目并保留结果。

## 待验证项

P3 首批身份、机构与访问基础已完成真实数据库验证（2026-12-09），见下方执行结果；后续切片按批次继续登记。

新增条目沿用以下字段；同一次变更可合并相关检查，待验证项不填写虚构的执行结果。版本优先填写提交号，未提交时填写基准提交和变更文件，执行前补充最终提交号或可定位的差异记录。

| 编号 | 切片 / FLOW、RULE | 代码版本 | 目标环境及迁移版本 | 待验证内容与通过条件 | 状态 |
| --- | --- | --- | --- | --- | --- |
| V-001 | P3 首批身份、机构与访问基础（FLOW-01、RULE-01、RULE-09、RULE-15、RULE-27 入驻部分、RULE-30 停用记录） | 基准 028c13a 加本地变更（apps/api/migrations、seeds、queries、internal/db、internal/store、integration、cmd/migrate、cmd/seed、sqlc.yaml、go.mod，scripts/verify/0001_identity.sql，未提交） | 服务器开发与集成环境，PostgreSQL 16.16，迁移版本 0001 | 空库执行迁移、重复执行无变化、down/up 往返且版本无 dirty、种子重复执行幂等、平台首位管理员重复创建不重复、外键与唯一约束、状态取值 check、审计追加；自动化集成测试执行 `TT_TEST_DATABASE_URL=... go test -count=1 -tags=integration ./...`，手工断言执行 `scripts/verify/0001_identity.sql`；通过条件：相关命令全部成功并保存输出 | 已通过 |
| V-002 | 最小关联演示数据（scripts/seed/0001_identity_demo.sql） | 基准 028c13a 加本地变更（scripts/seed、相关文档，未提交） | 服务器开发或演示数据库，PostgreSQL 16.16，迁移版本 0001，初始化种子已执行 | 连续执行两次幂等一致、机构—员工—角色—类别授权—审计关联可查、外键与唯一约束生效、演示账号不进入共享环境；通过条件：两次执行结果一致且关联查询符合预期 | 已通过 |

状态使用待集成验证、待业务验收、失败待修复或已通过；尚未实现所需测试时在待验证内容中注明。变更状态和完成条件以开发流程为准。

## 执行结果

每批验证、部署或压测按以下格式追加记录，时间使用北京时间；原始大日志与数据集不直接写入本文，记录可访问的保存位置。

```text
时间 / 执行人：
关联编号 / 验证范围：
代码版本 / 环境 / 迁移版本：
数据集参数或清单位置（适用时）：
实际命令或业务操作：
结果 / 日志或报告位置：
失败原因与剩余项（适用时）：
```

~~~text
时间 / 执行人：2026-12-09 09:35-09:54（服务器时间，北京时间）/ DSH
关联编号 / 验证范围：V-001、V-002，P3 首批身份、机构与访问基础
代码版本 / 环境 / 迁移版本：基准 028c13a 加本地变更（未提交）；Ubuntu 24.04.4，4 核 7.4 GB，PostgreSQL 16.16（宿主机安装，仅监听 127.0.0.1:5432），经 SSH 隧道访问；迁移版本 0001
数据集参数或清单位置（适用时）：测试库 traveltrace_test 与演示库 traveltrace_demo；演示数据见 scripts/seed/0001_identity_demo.sql
实际命令或业务操作：
- go run ./cmd/migrate -direction up 连续两次、down -steps 1、再 up，版本均为 1 且 dirty=false
- go run ./cmd/seed 连续两次，首次创建平台首位管理员，第二次跳过
- TT_TEST_DATABASE_URL=... go test -count=1 -tags=integration ./integration -v，5 个子测试全部通过
- scripts/verify/0001_identity.sql 在测试库执行，11 张表、迁移版本、种子数量、手机号唯一、状态 check、机构外键、系统角色部分唯一索引、类别授权唯一、治理记录外键断言全部通过，脚本回滚测试数据
- 演示库执行 scripts/seed/0001_identity_demo.sql 两次，第二次插入 0 行；关联计数 org=3、staff=3、visitor=1、category_auth=1、staff_role=3、demo_audit=1
- 审计与触发器抽查：staff.seed_admin 审计 1 条、platform_admin 角色分配 1 条、public 表 12 张（含 schema_migrations）、updated_at 触发器生效
结果 / 日志或报告位置：通过，退出码均 0；原始输出保存在本机会话记录，未提交大日志
失败原因与剩余项（适用时）：数据库当前为宿主机安装的 PostgreSQL 16（Docker 镜像拉取受网络限制），容器化迁移待网络可用后在部署批次处理，不影响本批验证结论
~~~
