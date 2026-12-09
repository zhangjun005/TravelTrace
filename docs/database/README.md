# 数据库设计

对应 [阶段计划](../requirements/design-plan.md) 的 P3，先细化当前业务切片所需的数据设计，再同步实现迁移与数据层基础。

本文件维护概念结构、关系基数、版本边界、逻辑表结构、物理类型、约束、索引依据和迁移策略，引用业务流程与规则编号。数据库与访问方案的最终选型同步到 [技术选型](../../techSelection.md)。

当前进展：选型已确定，全局核心实体走查完成；首批切片（身份、机构与访问基础）、第二批（机构资料与主页，含旧字段升级回填）、第三批（游客注销与个人资料生命周期）均已实现并分别于 2026-12-09 通过服务器真实 PostgreSQL 验证，见 [验证记录](../development/verification.md)。后续切片按 [开发流程](../development/README.md#阶段推进) 增量补齐，不预先为全部业务完成物理设计。

## 选型与通用约定

| 项目 | 选择 | 依据与说明 |
| --- | --- | --- |
| 关系型数据库 | PostgreSQL 16 | 需求含互斥适用区间（RULE-03）、部分索引、JSONB 快照与精确十进制，候选见 [技术选型](../../techSelection.md)。服务器当前为宿主机安装的 PostgreSQL 16，仅监听回环地址（Docker 容器化切换待部署批次）；本地不部署数据库容器，经 SSH 隧道访问 |
| 驱动与访问 | pgx v5 连接池 + sqlc 生成查询代码 | SQL 与 Go 类型在编译期对齐，贴合数据库实验主题；生成代码在 `internal/store`，查询原文在 `apps/api/queries` |
| 迁移工具 | golang-migrate，嵌入 `apps/api/migrations` 由 `cmd/migrate` 执行 | 只增迁移：已应用迁移不再改写，结构与数据变更新增文件，见 [开发流程](../development/README.md#服务器验证批次) |
| 主键 | `bigint generated always as identity` | 库内自增；对外契约使用不透明标识由 P4 接口层另行约定 |
| 金额 | `numeric(12,2)`，Go 侧 `shopspring/decimal` | 单价非负、最多两位小数、精确十进制，见 RULE-04 |
| 时间 | `timestamptz` 存 UTC，展示与截止判定按北京时间 | 截止以服务端时间为准，见业务流程“状态与转换” |
| 状态列 | `text` + `check` 约束，取值引用 business-flows 状态表 | 不使用 PostgreSQL enum 类型，便于按切片增量演进；转换合法性在业务层校验 |
| 快照 | 稳定查询字段用列，材料与计算依据用 `jsonb` | 版本与确认快照保留计算依据，见 RULE-02、RULE-04 |
| 归属 | 机构范围记录带 `org_id`，个人范围记录带账号 `id`，读写在查询中校验归属（RULE-01） | 不依赖前端传入范围；行级安全（RLS）作为 P4 纵深防御候选，本期不启用 |
| 历史 | 不可变版本行 + 引用版本号；业务历史不物理删除；游客注销为删除或匿名化必要个人字段（RULE-32） | 停用、撤回、替换与关闭保留原记录，见 RULE-08、RULE-09 |
| 审计 | `sys_audit_log` 追加写，记录操作人、时间、动作、对象与原因 | 覆盖 RULE-09 要求的操作；业务表不承担审计职责 |
| 命名 | `snake_case` 单数表名 + 模块前缀：`iam_` 身份机构、`ref_` 参考数据、`sys_` 系统；后续 `trv_` 行程方案、`sup_` 供应、`prc_` 计价报价、`col_` 协作交付 | 前缀即领域边界，便于定位与后续拆分 |

通用列：业务表带 `created_at`、`updated_at`（`timestamptz not null default now()`），`updated_at` 由触发器 `sys_touch_updated_at()` 维护。外键默认 `on delete restrict`，仅从属关系（角色权限、员工角色）使用 `on delete cascade`，删除历史业务数据一律通过状态与匿名化表达。

## 概念结构

### 领域与实体

以下为全局走查结果。归属与关系用于确定外键和归属条件，版本对象与状态对象在后续小节展开；未落地实体在对应切片实现。

| 领域 | 实体（以当前草案命名） | 归属与作用域 | 关键关系与约束 |
| --- | --- | --- | --- |
| 身份与机构 | 机构、机构资质审核版本、机构公开资料、员工账号、游客账号、游客治理记录、注销申请、角色、权限、角色权限、员工角色、供应商类别授权、审计日志 | 机构记录归属自身；账号绑定具体使用人；员工账号只属一个机构 | 机构 1—N 员工账号；员工账号 N—1 机构；角色按机构类型划分；类别授权按机构与类别唯一（RULE-15） |
| 行程与产品 | 行程、行程版本、行程项、行程地点、行程产品、产品发布版本、行程模板、收藏、结构化需求及版本 | 游客个人草稿归账号；旅行社产品、模板归机构 | 行程 1—N 版本；版本 1—N 行程项；产品 1—N 发布版本；版本被询价、产品、报价引用后不可变（RULE-02） |
| 方案与名单 | 游客出行方案、候选方案、询价、参与条目、服务参与项、身份补充记录、常用出行人档案、关系标签、档案标签、绑定邀请、账号绑定、单次名单关联 | 方案归发起账号与旅行社双方；档案与标签归账号；机构只读业务所需 | 方案 1—N 参与条目；方案 1—N 候选；询价 1—N 候选；每方案同时最多一份有效报价；同询价最多一个确认（RULE-06、RULE-07） |
| 供应 | 服务类别（参考）、资源、资源规格、服务时段、本社私有供应商、私有服务、供应条件版本（站内发布/专项回复/手工供价）、日期价格、暂停与可用性撤销、资源确认请求、请求回复 | 站内资源归供应商机构；私有供应商与手工供价归旅行社机构 | 资源 N—1 机构与类别；资源 1—N 规格；供应条件版本 1—N 日期价格；版本被报价引用后不可变（RULE-03、RULE-05、RULE-28、RULE-31） |
| 计价与报价 | 计价规则版本、规则条件、供价绑定、服务选项组、服务选项、选择记录、报价、报价明细、计价快照、内部成本估算版本 | 规则、绑定归旅行社；报价随方案双向可见 | 规则 1—N 条件；产品/方案 1—N 供价绑定；报价 1—N 明细与成本估算；同项目同优先级不可重叠（RULE-03、RULE-10、RULE-19、RULE-26） |
| 协作与交付 | 客户记录、合作清单、跟进任务、沟通记录、附件、业务事件、站内消息、问题反馈、处理记录、关闭记录、机构归档标记 | 客户、任务、归档归机构；沟通按业务参与方授权 | 消息 N—1 业务事件；附件 N—1 业务对象；归档标记按机构与对象唯一（RULE-20、RULE-21、RULE-22、RULE-24、RULE-25） |
| 治理与系统 | 部署初始化数据（平台机构、系统角色、初始权限、服务类别） | `ref_` 参考数据只读；`sys_` 仅供运维 | 初始化幂等，不重复创建；口令哈希不写入仓库（FLOW-01） |

### 关系基数

| 关系 | 基数 | 约束与依据 |
| --- | --- | --- |
| 机构—员工账号 | 1—N | 员工账号必须属于一个机构；机构停用后成员只读历史（DEC-02、RULE-08） |
| 机构—供应商类别授权 | 1—N（按类别唯一） | 每机构每类别一行当前状态；审核、撤销与重审改变状态（RULE-15） |
| 员工账号—角色 | N—M | 通过员工角色分配；角色机构类型须与员工机构一致，多角色取权限并集 |
| 账号—常用出行人档案 | 1—N | 档案归所有者，同一实际人可存在于不同账号（RULE-16） |
| 档案—关系标签 | N—M | 预置标签与自定义标签并存，一档案可多标签（RULE-16） |
| 档案—账号绑定 | 1—0..1 有效 | 每档案最多一个有效绑定，同一所有者名册同一账号最多绑定一份使用中档案（RULE-17） |
| 游客账号—出行方案 | 1—N（发起） | 方案另有归属旅行社；发起账号统一确认（FLOW-07） |
| 询价—候选方案 | 1—N | 每份候选独立行程、参数与报价；同询价最多确认一个（RULE-07） |
| 方案—参与条目 | 1—N | 条目含匿名生成、档案复制与临时填写；同方案同一档案或关联账号最多一名有效出行人（RULE-13、RULE-17） |
| 参与条目—服务参与项 | 1—N | 按服务与分类记录参与；合计须等于项目参与人数（RULE-13） |
| 行程—行程版本 | 1—N | 被引用版本不可变；新编辑产生新版本（RULE-02） |
| 行程版本—行程项 | 1—N | 按天有序，可关联资源或独立地点（FLOW-03） |
| 产品—发布版本 | 1—N | 新版本保留旧版本；游客方案保留所选版本（FLOW-08） |
| 机构—资源 | 1—N | 站内资源归供应商；私有资源归旅行社，两者不混用归属（RULE-15、RULE-31） |
| 资源—供应条件版本 | 1—N | 站内发布、专项回复、手工供价分别标注来源；每版本 1—N 日期价格（RULE-03、RULE-28） |
| 供应条件版本—资源确认请求回复 | 0..1—1 | 专项回复对应一个请求与需求版本；旧回复保留条件效力（FLOW-05） |
| 产品/候选方案—供价绑定 | 1—N | 按细分服务项与互斥区间绑定；发布校验区间不重叠，运行时唯一命中（RULE-03） |
| 计价规则版本—规则条件 | 1—N | 条件含项目、日期、规格、数量区间与优先级；按版本冻结（RULE-10） |
| 报价—报价明细 | 1—N | 明细含来源类型、数量推导与金额；供应价与对客价分列（RULE-04） |
| 报价—计价快照 | 1—1..N | 保存行程、需求、名单、规则、供价与参数版本引用（RULE-02） |
| 报价—内部成本估算版本 | 1—N | 补录产生新内部版本，保留报价时依据（RULE-26） |
| 方案—确认记录 | 1—0..1 | 每方案最多一条确认，含所确认内容快照；同询价唯一确认（RULE-07） |
| 业务对象—沟通记录、附件 | 1—N | 按业务参与方与字段权限访问；引用版本保留（RULE-20、RULE-22） |
| 业务对象—机构归档标记 | 1—0..1（按机构） | 机构各自设置与恢复，不影响业务状态（RULE-25） |
| 业务事件—站内消息 | 1—N（按接收身份） | 同一事件对同一身份去重，回源校验当前授权（RULE-21） |

### 版本边界

不可变版本一经被引用即冻结；新变化产生新版本，历史可追溯。确认快照另行保存，保证确认时内容可解释（RULE-08）。

| 版本对象 | 冻结内容 | 引用方 | 变更与失效 |
| --- | --- | --- | --- |
| 行程版本 | 按天行程项、停留时长、地点或资源引用 | 询价、产品发布版本、候选方案、报价、确认快照 | 新编辑产生新版本；被引用版本保持原内容（RULE-02） |
| 结构化需求提交版本 | 日期弹性、人数、预算口径、偏好与服务限制 | 询价、报价 | 游客修改后另发询价，原提交版本保留（FLOW-04） |
| 机构资质审核版本 | 法定名称、证照与资质材料、审核意见 | 机构当前批准资料指针、关联业务校验 | 首次入驻与变更分别审核；批准后更新指针，旧版本保留（RULE-27） |
| 供应条件版本 | 资源、日期价格、人群与规格、数量范围、有效期、来源类型与采集依据 | 供价绑定、资源请求回复、报价明细 | 新版本发布保留旧版本；截止、撤回或依赖失效使其终结（RULE-05、RULE-28、RULE-31） |
| 计价规则版本 | 条件、优先级、单位、计算方式与有效条件 | 产品发布版本、候选方案、报价 | 停用停止新计算，已有报价按原版本执行（RULE-11） |
| 行程产品发布版本 | 行程版本、适用条件、展示内容、规则版本与供价绑定 | 游客方案与选择记录 | 下架阻止新选择，既有方案按原条件继续（RULE-12） |
| 供价绑定 | 细分服务项、供价版本、适用互斥区间、选择人与来源 | 报价与计价快照 | 新绑定另行发布；区间重叠在发布时拒绝（RULE-03） |
| 报价（含计价快照） | 行程、需求、名单、服务选项、规则与供价版本、计算明细、截止时间 | 确认记录、替换历史、资料导出 | 替换、撤回、过期或失效终结；每方案同时最多一份有效报价（RULE-05、RULE-06） |
| 参与名单与计价依据 | 参与条目、服务参与、分类标准版本、人数与容量依据 | 报价参数版本、确认快照 | 人数或计价条件变化另存参数版本并重算（RULE-13） |
| 内部成本估算版本 | 分项成本、来源、完整性与估算结果 | 核价视图、报价时依据 | 补录形成新版本；对客条件变化须发布新报价（RULE-26） |
| 方案确认快照 | 所确认的行程、报价、名单与服务选项内容 | 后续查阅、资料导出 | 只写不改；后续业务变化按 RULE-08 保留（RULE-07） |
| 消息截止版本 | 截止时间、事件依据与接收身份 | 站内消息、到期提醒 | 每对象每截止版本只提醒一次（RULE-21） |

### 状态对象

带生命周期的对象只记录当前状态与转换依据，状态取值与转换条件以 [业务流程](../requirements/business-flows.md#状态与转换) 为唯一权威，数据库 `check` 约束只保证取值合法，转换合法性由业务层校验并写入审计。首批落地机构、员工账号、游客账号、供应商类别授权四类状态列，第二批增加机构资质审核版本状态，第三批增加游客注销申请状态；其余状态随对应切片增加。

终止型状态（已确认、已取消、已拒绝、已关闭、已失效、已撤回）不提供回退转换，需要继续业务时新建记录并关联来源（RULE-24、RULE-31）。

## 首批切片：身份、机构与访问基础

范围：FLOW-01 账号与机构入驻、RULE-01 归属与授权、RULE-09 日志与异常、RULE-15 类别授权、RULE-27 的入驻审核部分、RULE-30 的游客停用记录。依据是所有业务表都引用机构、账号与审计，必须先于其他切片落地。

暂不纳入本批：机构公开资料与资质变更审核版本（FLOW-18、RULE-27 变更部分）、游客注销申请与资料处置（FLOW-22、RULE-32）、员工多角色之外的权限细化。本批表结构为它们留出扩展位置：资质版本增加独立版本表并在 `iam_organization` 上增当前批准版本指针；注销增加申请与处置记录表；公开资料增加当前行与修订表。

### 表清单

#### ref_service_category

服务类别参考数据，供资源、类别授权与筛选共用；初始化由种子写入，业务不新增（新增类别按 EXT-06 走需求变更）。

| 字段 | 类型 | 空值 / 默认 | 约束与说明 |
| --- | --- | --- | --- |
| code | text | not null | 主键，稳定编码，如 `accommodation` |
| name | text | not null | 展示名，如“住宿” |
| sort_order | integer | not null default 0 | 展示顺序 |
| created_at | timestamptz | not null default now() | |

#### iam_organization

机构主体与入驻审核状态。平台运营机构由部署初始化写入；机构类型创建后不可改，类型调整按新机构入驻表达（RULE-27）。

| 字段 | 类型 | 空值 / 默认 | 约束与说明 |
| --- | --- | --- | --- |
| id | bigint identity | not null | 主键 |
| org_type | text | not null | check：`platform`、`agency`、`supplier` |
| name | text | not null | 机构名称；同名不合并，按机构身份区分 |
| status | text | not null default `'pending'` | check：`pending`、`active`、`rejected`、`suspended`；转换见状态表 |
| application_material | jsonb | null | 首次入驻申请材料：联系人、业务资质材料引用、申请类别等；仅本机构授权员工与有权平台人员可见（RULE-27） |
| applied_at | timestamptz | null | 最近一次提交审核时间 |
| reviewed_by_staff_id | bigint | null | FK→`iam_staff_account`；须为平台运营机构员工（应用层校验） |
| reviewed_at | timestamptz | null | 审核时间 |
| review_comment | text | null | 通过或驳回意见 |
| created_at / updated_at | timestamptz | not null default now() | `updated_at` 由触发器维护 |

约束与索引：本期不设机构名称唯一，同名不合并、按机构身份区分；索引 `(org_type, status)` 供治理列表查询；`reviewed_by_staff_id` 外键在员工表建立后通过 `alter table` 添加（循环引用）。

#### iam_staff_account

机构员工账号，绑定具体使用人，只属一个机构（DEC-02）。口令哈希由账号初始化写入，不写入仓库与种子文件。

| 字段 | 类型 | 空值 / 默认 | 约束与说明 |
| --- | --- | --- | --- |
| id | bigint identity | not null | 主键 |
| org_id | bigint | not null | FK→`iam_organization`；员工只属一个机构 |
| display_name | text | not null | 使用人姓名或展示名 |
| phone | text | not null | 登录标识，全局唯一；手机号属个人信息，按字段权限展示 |
| email | text | null | 可选联系邮箱 |
| password_hash | text | not null | 哈希由部署初始化或改密写入，禁止明文与仓库内密钥 |
| status | text | not null default `'enabled'` | check：`enabled`、`disabled` |
| disabled_reason | text | null | 停用原因，停用时必填（应用层） |
| disabled_at | timestamptz | null | |
| disabled_by_staff_id | bigint | null | FK→自身，记录操作人 |
| created_at / updated_at | timestamptz | not null default now() | |

约束与索引：`unique (phone)`；索引 `(org_id, status)`；机构停用不级联修改员工状态，访问校验同时检查机构状态（RULE-08）。

#### iam_visitor_account

游客账号，归属具体个人，可组织多人同行（DEC-16）。游客治理停用与恢复由平台员工执行并记录依据（RULE-30）。

| 字段 | 类型 | 空值 / 默认 | 约束与说明 |
| --- | --- | --- | --- |
| id | bigint identity | not null | 主键 |
| display_name | text | not null | 展示名 |
| phone | text | not null | 登录标识，全局唯一 |
| email | text | null | 可选 |
| password_hash | text | not null | 同员工账号约定 |
| status | text | not null default `'enabled'` | check：`enabled`、`disabled` |
| disabled_reason | text | null | 停用原因，平台员工填写 |
| disabled_at | timestamptz | null | |
| disabled_by_staff_id | bigint | null | FK→`iam_staff_account`，须有游客治理权限 |
| created_at / updated_at | timestamptz | not null default now() | |

约束与索引：`unique (phone)`；索引 `(status)`。

#### iam_visitor_status_record

游客账号停用或恢复的治理记录（RULE-30）。账号当前状态另存于账号表，本表只追加。

| 字段 | 类型 | 空值 / 默认 | 约束与说明 |
| --- | --- | --- | --- |
| id | bigint identity | not null | 主键 |
| visitor_id | bigint | not null | FK→`iam_visitor_account` |
| action | text | not null | check：`suspend`、`restore` |
| reason | text | not null | 操作原因与依据 |
| operator_staff_id | bigint | not null | FK→`iam_staff_account`，记录操作人 |
| created_at | timestamptz | not null default now() | 操作时间 |

索引：`(visitor_id, created_at)`。

#### iam_role

员工角色。按机构类型划分系统角色模板；机构后续可自定义角色（org_id 非空）。管理员身份由角色表达，不另设布尔列。

| 字段 | 类型 | 空值 / 默认 | 约束与说明 |
| --- | --- | --- | --- |
| id | bigint identity | not null | 主键 |
| org_type | text | not null | check：`platform`、`agency`、`supplier`；决定可授予的业务权限范围 |
| org_id | bigint | null | FK→`iam_organization`；`null` 表示该机构类型的系统角色模板 |
| code | text | not null | 角色编码，如 `agency_admin` |
| name | text | not null | 展示名 |
| description | text | null | |
| is_system | boolean | not null default false | 系统角色不可删除或改名 |
| created_at | timestamptz | not null default now() | |

约束与索引：`org_id is null` 与 `org_id is not null` 各建部分唯一索引 `(org_type, code)`、`(org_id, code)`；索引 `(org_type)`。自定义角色的 `org_type` 须与其 `org_id` 对应机构的类型一致（应用层校验）。

#### iam_permission

权限点目录，按操作定义，编码稳定。目录随 P4 鉴权实现增量补齐，本批只写首批操作所需权限。

| 字段 | 类型 | 空值 / 默认 | 约束与说明 |
| --- | --- | --- | --- |
| code | text | not null | 主键，如 `iam.member.manage` |
| name | text | not null | 展示名 |
| module | text | not null | 所属模块，如 `iam` |
| description | text | null | |

#### iam_role_permission

角色与权限的多对多分配。

| 字段 | 类型 | 空值 / 默认 | 约束与说明 |
| --- | --- | --- | --- |
| role_id | bigint | not null | FK→`iam_role`，`on delete cascade` |
| permission_code | text | not null | FK→`iam_permission` |
| created_at | timestamptz | not null default now() | |

约束与索引：主键 `(role_id, permission_code)`；索引 `(permission_code)` 供按权限反查角色。

#### iam_staff_role

员工与角色分配，多角色取权限并集（RULE-01 的操作权限部分）。分配与撤销写入审计（RULE-09）。

| 字段 | 类型 | 空值 / 默认 | 约束与说明 |
| --- | --- | --- | --- |
| staff_id | bigint | not null | FK→`iam_staff_account`，`on delete cascade` |
| role_id | bigint | not null | FK→`iam_role`，`on delete restrict` |
| granted_by_staff_id | bigint | null | FK→`iam_staff_account`，记录授权人 |
| granted_at | timestamptz | not null default now() | |

约束与索引：主键 `(staff_id, role_id)`；索引 `(role_id)`。角色与员工机构类型一致由应用层校验。

#### iam_supplier_category_authorization

服务供应商的类别申请与授权当前状态（RULE-15）。每机构每类别一行，历史通过审核动作与审计日志保留；已驳回或已撤销后重新申请回到待审核。

| 字段 | 类型 | 空值 / 默认 | 约束与说明 |
| --- | --- | --- | --- |
| id | bigint identity | not null | 主键 |
| org_id | bigint | not null | FK→`iam_organization`；须为 `supplier` 类型（应用层） |
| category_code | text | not null | FK→`ref_service_category` |
| status | text | not null default `'pending'` | check：`pending`、`authorized`、`rejected`、`revoked` |
| material | jsonb | null | 该类别资质材料引用与说明 |
| submitted_by_staff_id | bigint | null | FK→`iam_staff_account`，申请提交人 |
| submitted_at | timestamptz | null | |
| reviewed_by_staff_id | bigint | null | FK→`iam_staff_account`，须为平台员工 |
| reviewed_at | timestamptz | null | |
| review_comment | text | null | 审核意见 |
| revoked_by_staff_id | bigint | null | FK→`iam_staff_account`，撤销操作人 |
| revoked_at | timestamptz | null | |
| revoke_reason | text | null | 撤销原因与影响范围 |
| created_at / updated_at | timestamptz | not null default now() | |

约束与索引：`unique (org_id, category_code)`；索引 `(status)`。状态转换：`pending → authorized / rejected`、`authorized → revoked`、`rejected / revoked → pending`（重审），转换在业务层校验并记录操作人、时间与原因（RULE-09）。

#### sys_audit_log

审计日志，追加写。覆盖账号治理、成员与角色变更、机构与类别审核、供价与规则发布、报价替换、确认与关闭等 RULE-09 要求记录的操作。

| 字段 | 类型 | 空值 / 默认 | 约束与说明 |
| --- | --- | --- | --- |
| id | bigint identity | not null | 主键 |
| actor_type | text | not null | check：`staff`、`visitor`、`system` |
| actor_id | bigint | null | 对应账号 id；`system` 为空 |
| actor_org_id | bigint | null | FK→`iam_organization`，操作时所属机构 |
| action | text | not null | 动作编码，如 `visitor.suspend` |
| object_type | text | not null | 对象类型，如 `iam_visitor_account` |
| object_id | bigint | null | 对象 id；批量对象写 `detail` |
| reason | text | null | 原因或结果摘要 |
| detail | jsonb | null | 补充依据，不含多余个人敏感信息 |
| occurred_at | timestamptz | not null default now() | 事件时间 |

索引：`(object_type, object_id)`、`(actor_type, actor_id, occurred_at)`、`(occurred_at)`。本表不提供更新与删除路径。

### 关键不变量

1. 员工账号只属一个机构；角色机构类型与员工所属机构类型一致，多角色取权限并集（DEC-02、RULE-01）。
2. 机构的审核人、类别审核人与游客停用操作人必须是平台运营机构员工，且具备对应权限；归属与权限同时校验，传入记录标识不得扩大范围（RULE-01）。
3. 每机构每服务类别只有一行当前授权，撤销后旧记录不再授权新业务；重审通过后恢复该类别，旧终结业务按 RULE-08 保留。
4. 状态列只允许业务规则列出的取值；转换、操作人、时间、原因写入审计，无法转换的请求返回当前状态（RULE-09）。
5. 历史业务数据不物理删除；游客注销按 RULE-32 删除或匿名化必要个人字段，其余记录保留。
6. 迁移只增不改；种子对参考数据与系统角色幂等，不覆盖已有人工数据。

### 迁移、代码与种子位置

| 内容 | 位置 | 说明 |
| --- | --- | --- |
| 结构迁移 | `apps/api/migrations/0001_identity.*`、`0002_org_profile.*`、`0003_visitor_deletion.*` | golang-migrate 命名，嵌入二进制 |
| 迁移命令 | `apps/api/cmd/migrate` | 读取 `DATABASE_URL`，执行 `up`/`down -n`，输出当前版本 |
| 生成查询 | `apps/api/queries/identity.sql`、`org_profile.sql`、`visitor_deletion.sql` → `apps/api/internal/store` | sqlc 生成，`sqlc.yaml` 维护 schema 与查询路径 |
| 连接池 | `apps/api/internal/db` | pgxpool 构造、健康检查、关闭 |
| 种子数据 | `apps/api/seeds/0001_platform.sql` | 服务类别、系统角色、首批权限与角色权限 |
| 初始化命令 | `apps/api/cmd/seed` | 应用种子；读取环境变量创建平台首位管理员（口令哈希运行时生成，不落仓库） |
| 演示数据 | `scripts/seed/0001_identity_demo.sql`、`0002_org_profile_demo.sql`、`0003_visitor_deletion_demo.sql` | 各切片最小关联样例，显式导入指定开发或演示库，演示口令仅演示用途 |
| 本地检查 | `apps/api` | `gofmt -l .`、`go vet ./...`、`go test ./...`、`go build ./...`；本地无数据库，迁移与种子行为登记为待验证项 |

### 种子与初始化

- 平台运营机构：名称 `TravelTrace 平台运营`，类型 `platform`，状态 `active`，由初始化命令创建并记录审计；重复执行不重复创建。
- 系统角色：每类机构提供管理员与普通员工角色（`platform_admin`、`platform_staff`、`agency_admin`、`agency_staff`、`supplier_admin`、`supplier_staff`）。
- 首批权限：成员管理、角色查看、机构入驻审核、类别审核与撤销、游客账号治理、审计查看，供 P4 鉴权逐项接入。
- 平台首位管理员：由 `cmd/seed` 读取受控环境变量创建，口令哈希运行时生成；仓库与种子文件不保存明文或固定哈希。

## 第二批切片：机构资料与主页

范围：FLOW-18 机构资料与主页维护、RULE-27 的资质变更审核部分。机构资质材料从 0001 的单一字段升级为不可变版本，公开主页改为当前行加修改快照。

不纳入本批：公开资料与资质材料的附件表（附件接入后替换 `logo_ref` 与 `material` 中的引用）、资质失效对报价的连带处理（报价切片按 RULE-05、RULE-27 实现）。

### 表清单

#### iam_org_qualification_version

| 字段 | 类型 | 空值 / 默认 | 约束与说明 |
| --- | --- | --- | --- |
| id | bigint identity | not null | 主键 |
| org_id | bigint | not null | FK→`iam_organization` |
| version_no | integer | not null | 机构内递增，`unique (org_id, version_no)` |
| status | text | not null default `'pending'` | check：`pending`、`approved`、`rejected`、`withdrawn` |
| legal_name | text | null | 主体法定名称 |
| license_no | text | null | 证照编号 |
| material | jsonb | not null default `'{}'` | 证照与资质材料引用及说明 |
| submitted_by_staff_id | bigint | null | FK→`iam_staff_account`，申请提交人 |
| submitted_at | timestamptz | null | 提交时间 |
| reviewed_by_staff_id | bigint | null | FK→`iam_staff_account`，须为平台员工 |
| reviewed_at | timestamptz | null | 审核时间 |
| review_comment | text | null | 审核意见 |
| withdrawn_at | timestamptz | null | 申请方撤销时间 |
| created_at / updated_at | timestamptz | not null default now() | `updated_at` 由触发器维护 |

约束与索引：同一机构同时最多一份待审核申请，`create unique index ... (org_id) where status = 'pending'`；索引 `(org_id, status)` 供审核队列与历史查询。

#### iam_organization 变更

| 变更 | 说明 |
| --- | --- |
| 新增 `current_qualification_version_id` | FK→`iam_org_qualification_version`；待审期间沿用该版本，批准后更新 |
| 删除 `application_material` | 数据在 0002 回填为各机构第 1 版资质记录后删除 |

#### iam_org_public_profile

| 字段 | 类型 | 空值 / 默认 | 约束与说明 |
| --- | --- | --- | --- |
| org_id | bigint | not null | 主键，FK→`iam_organization`（`on delete cascade`） |
| intro | text | null | 机构介绍 |
| logo_ref | text | null | 标识引用；附件表接入后改为附件标识 |
| contact_phone | text | null | 公开联系电话 |
| contact_email | text | null | 公开联系邮箱 |
| business_hours | text | null | 营业时间 |
| service_area | text | null | 服务区域描述；地图覆盖细化后评估结构化 |
| updated_by_staff_id | bigint | null | FK→`iam_staff_account`，最后修改人 |
| created_at / updated_at | timestamptz | not null default now() | |

#### iam_org_public_profile_revision

| 字段 | 类型 | 空值 / 默认 | 约束与说明 |
| --- | --- | --- | --- |
| id | bigint identity | not null | 主键 |
| org_id | bigint | not null | FK→`iam_organization`（`on delete cascade`） |
| snapshot | jsonb | not null | 保存时的公开资料快照 |
| changed_by_staff_id | bigint | null | FK→`iam_staff_account` |
| created_at | timestamptz | not null default now() | 修改时间 |

索引：`(org_id, created_at)` 供查看历史。

### 迁移与回填

0002 创建版本表、公开资料表与机构当前版本指针，并执行一次性回填：0001 的 `application_material` 转为各机构第 1 版资质记录（已启用或已停用机构记为 `approved`，待审核记为 `pending`，已驳回记为 `rejected`），批准版本写为当前版本指针，随后删除旧列。

回填只影响升级前已有申请材料的机构；新库在迁移后由种子与业务写入版本。下行迁移恢复空 `application_material` 列并删除新表，回填数据不写回旧列，仅用于测试库回滚。

### 关键不变量

1. 同一机构资质版本号唯一，且同时最多一份待审核申请；申请方可撤销，驳回后可重新提交新版本。
2. 当前批准版本指针必须指向本机构 `approved` 版本；待审期间页面与依赖业务沿用当前版本。
3. 公开资料每机构一行，保存即更新主页并追加修订快照，不经过平台审核；主体法定名称与证照变更走资质版本审核。
4. 审核与撤销记录操作人、时间与意见并写入审计（RULE-09、RULE-27）。

### 演示数据与验证

`scripts/seed/0002_org_profile_demo.sql` 为演示旅行社生成公开主页、首次修订快照与一份待审核资质变更；验证登记为 V-003，自动化集成测试位于 `apps/api/integration`，手工断言脚本为 `scripts/verify/0002_org_profile.sql`。

## 第三批切片：游客注销与个人资料生命周期

范围：FLOW-22 游客注销与个人资料处置、RULE-32 个人资料生命周期。

不纳入本批：会话与登录失效（P4 鉴权实现）、名册/绑定/未确认业务的实际清理（随对应切片实现）。本批建立注销申请与处置记录、账号匿名化字段，并登记各领域在注销时的处置义务。

### 表清单

#### iam_visitor_deletion_request

| 字段 | 类型 | 空值 / 默认 | 约束与说明 |
| --- | --- | --- | --- |
| id | bigint identity | not null | 主键 |
| visitor_id | bigint | not null | FK→`iam_visitor_account` |
| status | text | not null default `'processing'` | check：`processing`、`withdrawn`、`completed` |
| requested_at | timestamptz | not null default now() | 发起时间 |
| withdrawn_at | timestamptz | null | 撤回时间 |
| completed_at | timestamptz | null | 完成时间 |
| handled_by_staff_id | bigint | null | FK→`iam_staff_account`，处理人 |
| disposition | jsonb | null | 已删除或匿名化的字段与关联清单，不保留多余个人资料 |
| retention_plan | jsonb | null | 保留依据、字段与到期处置 |
| created_at / updated_at | timestamptz | not null default now() | `updated_at` 由触发器维护 |

约束与索引：同一游客同时最多一个处理中申请，`create unique index ... (visitor_id) where status = 'processing'`；索引 `(visitor_id, requested_at)`、`(status)`。

#### iam_visitor_account 变更

| 变更 | 说明 |
| --- | --- |
| `phone`、`password_hash` 允许为空 | 注销完成时匿名化；手机号唯一约束下多个空值可并存 |
| 新增 `deleted_at` | 注销完成时间；非空表示已注销并匿名化 |
| 新增 check | `deleted_at is null or status = 'disabled'`，注销账号不得处于启用状态 |

### 注销处置清单

后续切片新增包含个人数据或关联游客账号的表时，必须在本表登记处置方式，并在该切片验证中覆盖。

| 数据域 | 注销时的处置 | 实现位置 |
| --- | --- | --- |
| 账号与登录 | 申请生效后撤销登录会话、禁止新业务；完成时匿名化手机号、邮箱与口令并记录注销时间 | 本批表结构；会话与访问控制 P4 |
| 常用名册、关系标签、未确认同行资料 | 删除或匿名化；解除账号绑定与待回应邀请 | 名册与同行切片 |
| 未确认询价与方案 | 取消并终结，通知关联旅行社 | 询价与方案切片 |
| 已确认业务快照 | 按最小必要原则保留可解释业务所需字段，记录依据、字段与到期处置 | 报价与确认切片 |
| 处理记录 | 只保留处理结果、依据与时间，不含多余个人资料 | 本批 |

### 关键不变量

1. 同一游客同时最多一个处理中申请；处理中可撤回或完成，完成后不可恢复，撤回后可重新申请。
2. `deleted_at` 非空的账号必须处于停用状态；注销完成不物理删除历史业务数据。
3. 处置与留存计划记录删除或匿名化范围、保留依据与到期处置，不保留多余个人资料。
4. 各领域清理义务按处置清单随对应切片实现，未实现前不得把游客注销标记为全链路完成。

### 演示数据与验证

`scripts/seed/0003_visitor_deletion_demo.sql` 为演示游客生成处理中注销申请；完成与匿名化流程由验证脚本在回滚事务中覆盖。验证登记为 V-004，自动化集成测试位于 `apps/api/integration`，手工断言脚本为 `scripts/verify/0003_visitor_deletion.sql`。

## 后续切片与扩展位置

| 后续切片 | 新增内容 | 与已落地切片的关系 |
| --- | --- | --- |
| 附件与资料权限 | 附件表与业务对象关联，替换 `logo_ref`、`material` 中的引用 | 复用机构资料与审计，导出与权限按 RULE-22 |
| 行程、方案、名单 | `trv_` 前缀数据表与版本表 | 引用机构、员工、游客账号与角色权限 |
| 资源与供应 | `sup_` 前缀数据表与供应条件版本 | 引用服务类别、供应商机构与类别授权 |
| 计价与报价 | `prc_` 前缀数据表与绑定、快照 | 引用行程版本、供应条件版本、规则版本 |
| 协作、消息与治理 | `col_` 前缀数据表、关闭与归档、问题反馈 | 引用各领域业务对象与审计 |

## 真实数据库验证

本地不部署数据库容器，上述迁移、种子与数据层行为在服务器专用测试数据库验证，执行要求见 [服务器验证批次](../development/README.md#服务器验证批次)。自动化集成测试位于 `apps/api/integration`（`integration` 构建标签，读取 `TT_TEST_DATABASE_URL`），覆盖迁移重复执行、种子幂等与唯一、外键、状态约束；手工断言脚本在 `scripts/verify`，以回滚事务执行写测试，不保留测试数据。V-001、V-002 已于 2026-12-09 在服务器 PostgreSQL 16 通过；第二批 V-003 已登记待执行，执行记录见 [验证记录](../development/verification.md)。
