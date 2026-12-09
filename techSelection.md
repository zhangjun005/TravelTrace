# 旅行代理系统 - 全栈技术栈清单

## 零、项目概述
旅行代理数据库综合实验，但同时当成一个找校招/实习的全栈项目来做

## 一、 后端技术栈 (Go)

| 分类 | 技术/库 | 说明 |
| :--- | :--- | :--- |
| **开发语言** | **Go (1.25+)** | 核心后端开发语言 |
| **Web 框架** | **Gin** | HTTP 路由、参数绑定校验、中间件管理 |
| **关系型数据库** | **PostgreSQL 16（已选定）** | 核心关系型数据持久化；支持互斥区间排他约束、部分索引与 JSONB 快照，见 [数据库设计](docs/database/README.md) |
| **数据库访问** | **`pgx` v5 + `sqlc`（已选定）** | 类型安全 SQL 代码生成与连接池；查询原文在 apps/api/queries，生成代码在 internal/store |
| **数据库迁移** | **`golang-migrate`（已选定）** | 只增迁移，嵌入二进制由 apps/api/cmd/migrate 执行 |
| **缓存中间件** | **Redis 7.x (`go-redis/v9`)** | 高速缓存、Lua 脚本执行、分布式锁 |
| **并发控制工具** | **`golang.org/x/sync/singleflight`** | 并发请求合并，防缓存击穿 |
| **消息队列** | **RocketMQ** 或 **RabbitMQ** 或 **Kafka** | 异步消息通信、延时消息处理 |
| **身份认证** | **JWT (`golang-jwt/jwt/v5`)** | 无状态 Token 签发与校验 |
| **权限控制** | **RBAC**（自实现或 **`casbin`**） | 基于角色的访问控制 |
| **配置管理** | **Viper (`spf13/viper`)** | 解析 YAML/环境变量配置 |
| **日志库** | **Uber `zap`** | 结构化高性能日志记录 |

---

## 二、 前端技术栈 (Vue 3)

| 分类 | 技术/库 | 说明 |
| :--- | :--- | :--- |
| **核心框架** | **Vue 3 + TypeScript** | `<script setup>` 组合式 API 与强类型支持 |
| **构建工具** | **Vite** | 前端工程构建与本地开发热更新 |
| **UI 组件库** | **Arco Design (`@arco-design/web-vue`)** | 字节跳动开源中后台及通用 UI 组件库 |
| **地图组件** | **MapLibre GL JS + PMTiles（拟）** | 渲染自托管的湖北全省矢量底图，叠加行程点位与路线 |
| **状态管理** | **Pinia** | Vue 3 官方全局状态管理库 |
| **路由管理** | **Vue Router 4** | 前端单页应用路由与导航守卫 |
| **网络请求** | **Axios** | HTTP 客户端、请求/响应拦截器 |
| **工具库** | **Dayjs + Lodash-es** | 日期时间处理、防抖节流等常用工具函数 |
| **按需引入插件** | **`unplugin-vue-components` + `unplugin-auto-import`** | 组件与 API 自动按需导入 |

---

## 三、 部署、监控与压测工具链

| 分类 | 技术/工具 | 说明 |
| :--- | :--- | :--- |
| **容器化与编排** | **Docker + Docker Compose** | 服务镜像打包与服务器服务编排，本地按需运行地图，数据库依赖通过 SSH 隧道访问服务器 |
| **Web 服务器/网关** | **Nginx** | 前端静态资源托管、反向代理与跨域转发 |
| **离线底图准备** | **Protomaps PMTiles 区域裁剪（已验证）** | 部署前裁出湖北全省矢量底图，部署后通过 Nginx 提供 HTTP Range 读取，需要自行制图时可评估 Planetiler |
| **本地路线规划** | **Valhalla（样例已验证）** | 从湖北 OSM 数据生成路网，提供驾车和步行算路，并发容量待目标环境实测 |
| **指标采集** | **Prometheus (`prometheus/client_golang`)** | 采集 Go 运行时与 HTTP 接口指标 |
| **监控可视化** | **Grafana** | 渲染 QPS、P99 响应延迟等监控仪表盘 |
| **性能压测** | **wrk** 或 **Grafana k6** | 接口高并发基准压测与性能评估 |
