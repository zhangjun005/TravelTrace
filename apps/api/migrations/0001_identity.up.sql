-- 首批切片：身份、机构与访问基础
-- 范围：FLOW-01、RULE-01、RULE-09、RULE-15、RULE-27（入驻审核）、RULE-30（停用记录）
-- 约定见 docs/database/README.md

create or replace function sys_touch_updated_at()
returns trigger
language plpgsql
as $$
begin
    new.updated_at = now();
    return new;
end;
$$;

comment on function sys_touch_updated_at() is '维护业务表 updated_at';

-- 服务类别参考数据
create table ref_service_category (
    code        text primary key,
    name        text not null,
    sort_order  integer not null default 0,
    created_at  timestamptz not null default now()
);

comment on table ref_service_category is '服务类别参考数据，供资源、类别授权与筛选共用';

-- 机构主体与入驻审核状态
create table iam_organization (
    id                     bigint generated always as identity primary key,
    org_type               text not null,
    name                   text not null,
    status                 text not null default 'pending',
    application_material   jsonb,
    applied_at             timestamptz,
    reviewed_by_staff_id   bigint,
    reviewed_at            timestamptz,
    review_comment         text,
    created_at             timestamptz not null default now(),
    updated_at             timestamptz not null default now(),
    constraint iam_organization_org_type_check
        check (org_type in ('platform', 'agency', 'supplier')),
    constraint iam_organization_status_check
        check (status in ('pending', 'active', 'rejected', 'suspended'))
);

comment on table iam_organization is '机构主体与入驻审核状态；机构类型创建后不可改';
comment on column iam_organization.application_material is '首次入驻申请材料，仅本机构授权员工与有权平台人员可见';

create index idx_iam_organization_type_status on iam_organization (org_type, status);

-- 机构员工账号
create table iam_staff_account (
    id                     bigint generated always as identity primary key,
    org_id                 bigint not null references iam_organization (id),
    display_name           text not null,
    phone                  text not null,
    email                  text,
    password_hash          text not null,
    status                 text not null default 'enabled',
    disabled_reason        text,
    disabled_at            timestamptz,
    disabled_by_staff_id   bigint references iam_staff_account (id),
    created_at             timestamptz not null default now(),
    updated_at             timestamptz not null default now(),
    constraint iam_staff_account_status_check
        check (status in ('enabled', 'disabled')),
    constraint iam_staff_account_phone_key unique (phone)
);

comment on table iam_staff_account is '机构员工账号，绑定具体使用人且只属一个机构';
comment on column iam_staff_account.password_hash is '口令哈希由部署初始化或改密写入，禁止明文';

create index idx_iam_staff_account_org_status on iam_staff_account (org_id, status);

-- 员工表建立后再补机构的审核人外键（循环引用）
alter table iam_organization
    add constraint fk_iam_organization_reviewed_by
    foreign key (reviewed_by_staff_id) references iam_staff_account (id);

-- 游客账号
create table iam_visitor_account (
    id                     bigint generated always as identity primary key,
    display_name           text not null,
    phone                  text not null,
    email                  text,
    password_hash          text not null,
    status                 text not null default 'enabled',
    disabled_reason        text,
    disabled_at            timestamptz,
    disabled_by_staff_id   bigint references iam_staff_account (id),
    created_at             timestamptz not null default now(),
    updated_at             timestamptz not null default now(),
    constraint iam_visitor_account_status_check
        check (status in ('enabled', 'disabled')),
    constraint iam_visitor_account_phone_key unique (phone)
);

comment on table iam_visitor_account is '游客账号，归属具体个人，可组织多人同行';

create index idx_iam_visitor_account_status on iam_visitor_account (status);

-- 游客账号治理记录（只追加）
create table iam_visitor_status_record (
    id                 bigint generated always as identity primary key,
    visitor_id         bigint not null references iam_visitor_account (id),
    action             text not null,
    reason             text not null,
    operator_staff_id  bigint not null references iam_staff_account (id),
    created_at         timestamptz not null default now(),
    constraint iam_visitor_status_record_action_check
        check (action in ('suspend', 'restore'))
);

comment on table iam_visitor_status_record is '游客账号停用或恢复的治理记录，只追加';

create index idx_iam_visitor_status_record_visitor
    on iam_visitor_status_record (visitor_id, created_at);

-- 员工角色
create table iam_role (
    id           bigint generated always as identity primary key,
    org_type     text not null,
    org_id       bigint references iam_organization (id),
    code         text not null,
    name         text not null,
    description  text,
    is_system    boolean not null default false,
    created_at   timestamptz not null default now(),
    constraint iam_role_org_type_check
        check (org_type in ('platform', 'agency', 'supplier'))
);

comment on table iam_role is '员工角色；org_id 为空表示该机构类型的系统角色模板';

create unique index uq_iam_role_system_scope
    on iam_role (org_type, code) where org_id is null;
create unique index uq_iam_role_org_scope
    on iam_role (org_id, code) where org_id is not null;
create index idx_iam_role_org_type on iam_role (org_type);

-- 权限点目录
create table iam_permission (
    code         text primary key,
    name         text not null,
    module       text not null,
    description  text
);

comment on table iam_permission is '权限点目录，编码稳定，随 P4 鉴权增量补齐';

-- 角色权限
create table iam_role_permission (
    role_id         bigint not null references iam_role (id) on delete cascade,
    permission_code text not null references iam_permission (code),
    created_at      timestamptz not null default now(),
    primary key (role_id, permission_code)
);

comment on table iam_role_permission is '角色与权限的多对多分配';

create index idx_iam_role_permission_permission on iam_role_permission (permission_code);

-- 员工角色分配
create table iam_staff_role (
    staff_id             bigint not null references iam_staff_account (id) on delete cascade,
    role_id              bigint not null references iam_role (id) on delete restrict,
    granted_by_staff_id  bigint references iam_staff_account (id),
    granted_at           timestamptz not null default now(),
    primary key (staff_id, role_id)
);

comment on table iam_staff_role is '员工与角色分配，多角色取权限并集';

create index idx_iam_staff_role_role on iam_staff_role (role_id);

-- 供应商类别申请与授权当前状态
create table iam_supplier_category_authorization (
    id                    bigint generated always as identity primary key,
    org_id                bigint not null references iam_organization (id),
    category_code         text not null references ref_service_category (code),
    status                text not null default 'pending',
    material              jsonb,
    submitted_by_staff_id bigint references iam_staff_account (id),
    submitted_at          timestamptz,
    reviewed_by_staff_id  bigint references iam_staff_account (id),
    reviewed_at           timestamptz,
    review_comment        text,
    revoked_by_staff_id   bigint references iam_staff_account (id),
    revoked_at            timestamptz,
    revoke_reason         text,
    created_at            timestamptz not null default now(),
    updated_at            timestamptz not null default now(),
    constraint iam_supplier_category_authorization_status_check
        check (status in ('pending', 'authorized', 'rejected', 'revoked')),
    constraint iam_supplier_category_authorization_org_category_key
        unique (org_id, category_code)
);

comment on table iam_supplier_category_authorization is '供应商类别申请与授权当前状态，每机构每类别一行';

create index idx_iam_supplier_category_authorization_status
    on iam_supplier_category_authorization (status);

-- 审计日志（只追加）
create table sys_audit_log (
    id           bigint generated always as identity primary key,
    actor_type   text not null,
    actor_id     bigint,
    actor_org_id bigint references iam_organization (id),
    action       text not null,
    object_type  text not null,
    object_id    bigint,
    reason       text,
    detail       jsonb,
    occurred_at  timestamptz not null default now(),
    constraint sys_audit_log_actor_type_check
        check (actor_type in ('staff', 'visitor', 'system'))
);

comment on table sys_audit_log is '审计日志，追加写，不提供更新与删除路径';

create index idx_sys_audit_log_object on sys_audit_log (object_type, object_id);
create index idx_sys_audit_log_actor on sys_audit_log (actor_type, actor_id, occurred_at);
create index idx_sys_audit_log_occurred_at on sys_audit_log (occurred_at);

-- updated_at 触发器
create trigger trg_iam_organization_touch_updated_at
    before update on iam_organization
    for each row execute function sys_touch_updated_at();

create trigger trg_iam_staff_account_touch_updated_at
    before update on iam_staff_account
    for each row execute function sys_touch_updated_at();

create trigger trg_iam_visitor_account_touch_updated_at
    before update on iam_visitor_account
    for each row execute function sys_touch_updated_at();

create trigger trg_iam_supplier_category_authorization_touch_updated_at
    before update on iam_supplier_category_authorization
    for each row execute function sys_touch_updated_at();
