# 部署与服务器

维护服务器环境、初始化、部署与回滚步骤，以及每次部署/压测的执行记录。可执行配置在 [deploy](../../deploy)，开发与验证流程见 [开发与测试](../development/README.md)，环境分工见其“环境与数据”一节。

服务器按需开机，关机后磁盘数据保留；正常开机沿用原数据与迁移版本。本地不部署数据库容器，数据库与 Redis 经 SSH 隧道访问服务器回环地址。

## 连接与密钥

- 服务器 SSH 别名与数据库口令记录在本机 `server.local.yml`，该文件被 `.gitignore` 忽略，禁止提交；仓库与文档只保留占位配置。
- 服务器部署环境变量写入 `/opt/traveltrace/.env`，同样不进入仓库。
- 数据库仅监听服务器回环地址，不直接暴露公网；本地通过 SSH 隧道访问：
  `ssh -N -L 5432:127.0.0.1:5432 HuaweiTravelTrace`

## 当前环境（2026-12-09 记录）

| 项目 | 内容 |
| --- | --- |
| 主机 | `HuaweiTravelTrace` → `1.92.65.67:22`（root） |
| 系统与资源 | Ubuntu 24.04.4 LTS，4 核 / 7.4 GB 内存 / 40 GB 磁盘 |
| 代码 | `/opt/traveltrace/src`，`47bd591`，浅克隆（`--depth 1`） |
| Docker | 29.1.3 + Compose 2.40.3，已安装并启用，暂无容器 |
| 数据库 | PostgreSQL 16.16（宿主机 apt 安装），仅 `127.0.0.1:5432`，库 `traveltrace_test`、`traveltrace_demo` |
| 网络 | GitHub、GHCR 可访问；Docker Hub 不可达（镜像拉取受限） |
| 验证 | P3 首批身份机构 V-001、V-002 已通过，记录见 [验证记录](../development/verification.md) |

当前数据库采用宿主机安装而非容器：Docker Hub 不可达导致 `postgres:16-alpine` 镜像无法拉取；容器化切换列入待完成项。

## 服务器初始化

1. 克隆仓库到 `/opt/traveltrace/src`（只读部署，不在服务器提交）。
2. 准备 `/opt/traveltrace/.env`，至少包含：

   ```text
   POSTGRES_USER=traveltrace
   POSTGRES_PASSWORD=<URL 安全口令>
   POSTGRES_DB=postgres
   TRAVELTRACE_PG_DATA=/opt/traveltrace/pgdata
   TRAVELTRACE_REDIS_DATA=/opt/traveltrace/redisdata
   TRAVELTRACE_DB_PORT=5432
   TRAVELTRACE_API_PORT=8081
   TRAVELTRACE_WEB_PORT=8088
   ```

3. 安装依赖与目录（幂等，root 执行）：

   ```sh
   # 当前宿主机数据库路径
   TRAVELTRACE_DB_PASSWORD='<口令>' deploy/scripts/server-init.sh --with-postgres
   # 仅 Docker 与目录（容器化数据库切换后使用）
   deploy/scripts/server-init.sh
   ```

4. 迁移与种子（可经 SSH 隧道在本地执行，或在服务器执行）：

   ```sh
   cd /opt/traveltrace/src/apps/api
   DATABASE_URL='postgres://traveltrace:<口令>@127.0.0.1:5432/traveltrace_test?sslmode=disable' go run ./cmd/migrate -direction up
   DATABASE_URL='...' TT_ADMIN_PHONE='<手机号>' TT_ADMIN_PASSWORD='<口令>' go run ./cmd/seed
   ```

5. 验证：本地设置 `TT_TEST_DATABASE_URL` 后运行 `go test -count=1 -tags=integration ./...`，并执行 `scripts/verify/0001_identity.sql`。

## 部署与回滚（骨架，P4 补齐）

- 应用镜像构建文件：[deploy/api/Dockerfile](../../deploy/api/Dockerfile)、[deploy/web/Dockerfile](../../deploy/web/Dockerfile)；编排骨架：[deploy/compose/app.yaml](../../deploy/compose/app.yaml)。
- 数据库编排：[deploy/compose/database.yaml](../../deploy/compose/database.yaml)；地图服务由仓库根目录 `compose.yaml` 单独编排。
- 当前仅数据库可用，API/Web/Redis 编排在 P4 业务接口与鉴权就绪后接入；镜像构建需可用的基础镜像源，尚未实际构建。
- 计划步骤：`git pull` → `docker compose --env-file /opt/traveltrace/.env -f deploy/compose/app.yaml build` → `up -d` → 检查 `/api/health`、日志与业务链路。回滚时恢复上一提交并重新 `up -d`，数据库按备份恢复方案处理。

## 备份与恢复

- 宿主机数据库：`su - postgres -c "pg_dump -Fc -d traveltrace_test -f /opt/traveltrace/backups/$(date +%Y%m%d-%H%M)-traveltrace_test.dump"`，备份目录权限限制为 root。
- 恢复：`su - postgres -c "pg_restore -C -d postgres /opt/traveltrace/backups/<文件>"`；恢复前确认目标库与当前迁移版本。
- 容器化后改用 `docker compose exec -T database pg_dump ...`，数据卷仍位于 `/opt/traveltrace/pgdata`。
- 备份保留期限与异地副本在上线前确定。

## 待完成

- API、Web、Redis 与服务编排接入真实业务（P4）。
- 数据库容器化切换（依赖可用的镜像源）。
- 地图与算路服务上服务器并在 Nginx 接入 `/maps/`、`/routing/`。
- HTTPS 与域名、防火墙策略、备份自动化与保留策略。
- 服务器按需开机的一键启动/停止脚本。

## 执行记录

每次初始化、部署、回滚或服务器压测追加记录：时间（北京时间）、提交号、环境、实际命令、结果与剩余项。

~~~text
时间 / 执行人：2026-12-09 09:20-10:00（北京时间）/ DSH
环境 / 提交号：Ubuntu 24.04.4 服务器；代码 47bd591（浅克隆到 /opt/traveltrace/src）
实际命令：apt 安装 docker.io、docker-compose-v2 与 postgresql 16；创建 traveltrace_test、traveltrace_demo；SSH 隧道执行迁移、种子、集成测试与断言脚本
结果：PostgreSQL 16.16 运行且仅监听回环；P3 首批 V-001、V-002 验证通过；Docker 已安装但无容器（镜像拉取受限）
剩余项：部署骨架已入库；应用编排、容器化数据库、地图服务与 HTTPS 待后续批次
~~~

~~~text
时间 / 执行人：2026-12-09 10:31（北京时间）/ DSH
环境 / 提交号：本地仓库；部署骨架首个版本
实际命令：整理服务器初始化脚本、应用编排与镜像构建文件，文档记录当前服务器环境；服务器上校验 `bash -n`、`docker compose config`（app.yaml、database.yaml）并重复执行 `server-init.sh --with-postgres`（退出码 0，账号与数据库均跳过）
结果：deploy/ 骨架与本文入库；初始化脚本可幂等执行、Compose 配置可渲染；镜像构建未执行（基础镜像源受限）
剩余项：完整应用部署随 P4 接入，镜像构建在可用镜像源后验证
~~~

~~~text
时间 / 执行人：2026-12-09 11:35-12:05（北京时间）/ DSH
环境 / 提交号：服务器 PostgreSQL 16.16；本地基准 8abaf60 加未提交变更（0002 机构资料、0003 游客注销）
实际命令：测试库迁移至版本 3 并做 down/up 往返；演示库从版本 1 升级至 3 并验证旧字段回填；执行集成测试、断言脚本与演示数据
结果：V-003（第二批机构资料与主页）通过；测试库与演示库迁移版本均为 3；服务器仍无容器
剩余项：V-004（第三批游客注销）待验证
~~~

~~~text
时间 / 执行人：2026-12-09 13:10-13:25（北京时间）/ DSH
环境 / 提交号：服务器 PostgreSQL 16.16；测试库与演示库均为迁移版本 3；本地基准 8abaf60 加未提交变更
实际命令：完整集成测试（身份 5 + 机构资料 7 + 游客注销 7 共 19 个子测试）、scripts/verify/0003_visitor_deletion.sql、演示库执行 scripts/seed/0003_visitor_deletion_demo.sql 两次
结果：V-004 通过；断言脚本修复两处 PL/pgSQL 变量与列名歧义后全绿；演示数据两次执行幂等
剩余项：P3 三批均已验证，服务器仍无容器，完整应用部署待 P4
~~~
