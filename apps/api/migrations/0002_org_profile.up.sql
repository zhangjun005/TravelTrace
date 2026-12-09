-- 第二批切片：机构资料与主页
-- 范围：FLOW-18 机构资料与主页维护、RULE-27 的资质变更审核部分
-- 说明：
--   1. 机构资质审核改为版本化：每次提交形成新版本，批准后更新机构当前批准版本指针；
--   2. 公开资料无平台审核，保存即更新主页，修改记录以修订快照保留；
--   3. 一次性回填：0001 中 organization.application_material 转为第 1 版资质记录后删除该列。

create table iam_org_qualification_version (
    id                    bigint generated always as identity primary key,
    org_id                bigint not null references iam_organization (id),
    version_no            integer not null,
    status                text not null default 'pending',
    legal_name            text,
    license_no            text,
    material              jsonb not null default '{}'::jsonb,
    submitted_by_staff_id bigint references iam_staff_account (id),
    submitted_at          timestamptz,
    reviewed_by_staff_id  bigint references iam_staff_account (id),
    reviewed_at           timestamptz,
    review_comment        text,
    withdrawn_at          timestamptz,
    created_at            timestamptz not null default now(),
    updated_at            timestamptz not null default now(),
    constraint iam_org_qualification_version_status_check
        check (status in ('pending', 'approved', 'rejected', 'withdrawn')),
    constraint iam_org_qualification_version_no_positive
        check (version_no > 0),
    constraint iam_org_qualification_version_no_key
        unique (org_id, version_no)
);

comment on table iam_org_qualification_version is '机构资质审核版本；每机构第 1 版来自首次入驻，后续变更新增版本';
comment on column iam_org_qualification_version.status is 'pending 待审核、approved 已批准、rejected 已驳回、withdrawn 已撤销';
comment on column iam_org_qualification_version.material is '证照与资质材料引用及说明，只看本机构授权员工与有权平台人员';

-- 同一机构同时最多一份待审核申请
create unique index uq_iam_org_qualification_version_pending
    on iam_org_qualification_version (org_id) where status = 'pending';
create index idx_iam_org_qualification_version_org_status
    on iam_org_qualification_version (org_id, status);

-- 机构当前批准的资质版本
alter table iam_organization
    add column current_qualification_version_id bigint
    references iam_org_qualification_version (id);
comment on column iam_organization.current_qualification_version_id is '当前批准的资质版本；待审期间沿用该版本';

-- 公开资料当前行（无平台审核，保存即更新）
create table iam_org_public_profile (
    org_id               bigint primary key references iam_organization (id) on delete cascade,
    intro                text,
    logo_ref             text,
    contact_phone        text,
    contact_email        text,
    business_hours       text,
    service_area         text,
    updated_by_staff_id  bigint references iam_staff_account (id),
    created_at           timestamptz not null default now(),
    updated_at           timestamptz not null default now()
);

comment on table iam_org_public_profile is '机构公开主页资料当前行；按维护权限更新并保留修订记录';
comment on column iam_org_public_profile.logo_ref is '标识引用；附件表在后续切片接入后改为附件标识';

-- 公开资料修订快照（只追加）
create table iam_org_public_profile_revision (
    id                   bigint generated always as identity primary key,
    org_id               bigint not null references iam_organization (id) on delete cascade,
    snapshot             jsonb not null,
    changed_by_staff_id  bigint references iam_staff_account (id),
    created_at           timestamptz not null default now()
);

comment on table iam_org_public_profile_revision is '公开资料修改快照，只追加，用于回到历史内容';

create index idx_iam_org_public_profile_revision_org
    on iam_org_public_profile_revision (org_id, created_at);

-- 回填：首次入驻申请材料转为第 1 版资质记录
insert into iam_org_qualification_version (
    org_id, version_no, status, material, submitted_at,
    reviewed_by_staff_id, reviewed_at, review_comment
)
select
    o.id,
    1,
    case o.status
        when 'pending' then 'pending'
        when 'rejected' then 'rejected'
        else 'approved'
    end,
    coalesce(o.application_material, '{}'::jsonb),
    o.applied_at,
    o.reviewed_by_staff_id,
    o.reviewed_at,
    o.review_comment
from iam_organization o
where o.application_material is not null;

update iam_organization o
set current_qualification_version_id = v.id
from iam_org_qualification_version v
where v.org_id = o.id
  and v.version_no = 1
  and v.status = 'approved';

alter table iam_organization drop column application_material;

-- updated_at 触发器
create trigger trg_iam_org_qualification_version_touch_updated_at
    before update on iam_org_qualification_version
    for each row execute function sys_touch_updated_at();

create trigger trg_iam_org_public_profile_touch_updated_at
    before update on iam_org_public_profile
    for each row execute function sys_touch_updated_at();
