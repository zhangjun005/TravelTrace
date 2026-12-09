-- 第三批切片：游客注销与个人资料生命周期
-- 范围：FLOW-22 游客注销与个人资料处置、RULE-32 个人资料生命周期
-- 说明：
--   1. 注销申请独立成表，处理中可撤回，完成后不可恢复；
--   2. 账号完成注销时匿名化必要个人字段并记录处置与留存依据；
--   3. 名册、绑定、未确认业务等其他领域的清理义务随对应切片实现，清单见数据库设计。

create table iam_visitor_deletion_request (
    id                   bigint generated always as identity primary key,
    visitor_id           bigint not null references iam_visitor_account (id),
    status               text not null default 'processing',
    requested_at         timestamptz not null default now(),
    withdrawn_at         timestamptz,
    completed_at         timestamptz,
    handled_by_staff_id  bigint references iam_staff_account (id),
    disposition          jsonb,
    retention_plan       jsonb,
    created_at           timestamptz not null default now(),
    updated_at           timestamptz not null default now(),
    constraint iam_visitor_deletion_request_status_check
        check (status in ('processing', 'withdrawn', 'completed'))
);

comment on table iam_visitor_deletion_request is '游客注销申请与资料处置记录；完成后账号不可恢复';
comment on column iam_visitor_deletion_request.disposition is '已删除或匿名化的字段与关联清单，不保留多余个人资料';
comment on column iam_visitor_deletion_request.retention_plan is '保留依据、字段与到期处置，用于确认快照的最小保留';

-- 同一游客同时最多一个处理中申请
create unique index uq_iam_visitor_deletion_request_active
    on iam_visitor_deletion_request (visitor_id) where status = 'processing';
create index idx_iam_visitor_deletion_request_visitor
    on iam_visitor_deletion_request (visitor_id, requested_at);
create index idx_iam_visitor_deletion_request_status
    on iam_visitor_deletion_request (status);

-- 注销完成后允许匿名化：手机号与口令哈希可清空，并记录注销时间
alter table iam_visitor_account alter column phone drop not null;
alter table iam_visitor_account alter column password_hash drop not null;
alter table iam_visitor_account add column deleted_at timestamptz;

comment on column iam_visitor_account.deleted_at is '注销完成时间；非空表示账号已注销且个人字段已匿名化';

alter table iam_visitor_account
    add constraint iam_visitor_account_deleted_status_check
    check (deleted_at is null or status = 'disabled');

create trigger trg_iam_visitor_deletion_request_touch_updated_at
    before update on iam_visitor_deletion_request
    for each row execute function sys_touch_updated_at();
