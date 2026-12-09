-- 首批身份、机构与访问基础验证断言（验证记录 V-001）
-- 目标：服务器专用测试库，已执行 0001 迁移与 apps/api/seeds，未导入演示数据也可运行。
-- 用法（纯 SQL，可由 psql 或其他客户端执行）：
--   psql -v ON_ERROR_STOP=1 "$DATABASE_URL" -f scripts/verify/0001_identity.sql
-- 脚本以回滚事务执行写测试，不保留测试数据；任一断言失败即非零退出。

-- == 1 表结构与迁移版本 ==
do $$
declare
    expected text[] := array[
        'ref_service_category', 'iam_organization', 'iam_staff_account',
        'iam_visitor_account', 'iam_visitor_status_record', 'iam_role',
        'iam_permission', 'iam_role_permission', 'iam_staff_role',
        'iam_supplier_category_authorization', 'sys_audit_log'
    ];
    missing text;
begin
    select string_agg(t, ', ') into missing
    from unnest(expected) t
    where to_regclass('public.' || t) is null;
    if missing is not null then
        raise exception '缺少表：%', missing;
    end if;
    raise notice '11 张首批表均存在';
end $$;

do $$
declare
    current_version bigint;
    is_dirty boolean;
begin
    select version, dirty into current_version, is_dirty
    from schema_migrations
    order by version desc
    limit 1;
    if current_version is null or current_version < 1 then
        raise exception '迁移版本应至少为 1，实际为 %', current_version;
    end if;
    if is_dirty then
        raise exception '迁移处于 dirty 状态';
    end if;
    raise notice '迁移版本=% 且 dirty=false', current_version;
end $$;

-- == 2 初始化种子 ==
do $$
declare
    n integer;
begin
    select count(*) into n from ref_service_category;
    if n <> 5 then
        raise exception '服务类别应为 5 个，实际 % 个', n;
    end if;
    select count(*) into n from iam_role where org_id is null;
    if n <> 6 then
        raise exception '系统角色应为 6 个，实际 % 个', n;
    end if;
    select count(*) into n from iam_permission;
    if n < 6 then
        raise exception '权限点应不少于 6 个，实际 % 个', n;
    end if;
    select count(*) into n from iam_organization where org_type = 'platform';
    if n <> 1 then
        raise exception '平台运营机构应为 1 个，实际 % 个', n;
    end if;
    raise notice '参考数据、系统角色、权限点与平台机构符合预期';
end $$;

-- == 3 约束行为（事务内测试后回滚） ==
begin;

do $$
declare
    platform_org bigint;
    probe_phone text := '19900000001';
begin
    select id into platform_org from iam_organization where org_type = 'platform' limit 1;
    insert into iam_staff_account (org_id, display_name, phone, password_hash)
    values (platform_org, '约束测试账号', probe_phone, 'not-a-real-hash');
    begin
        insert into iam_staff_account (org_id, display_name, phone, password_hash)
        values (platform_org, '约束测试重复账号', probe_phone, 'not-a-real-hash');
        raise exception '手机号唯一约束未生效';
    exception
        when unique_violation then null;
    end;
    raise notice '手机号唯一约束生效';
end $$;

do $$
begin
    begin
        insert into iam_organization (org_type, name, status)
        values ('agency', '约束测试机构', 'unknown-status');
        raise exception '机构状态 check 约束未生效';
    exception
        when check_violation then null;
    end;
    raise notice '状态取值 check 约束生效';
end $$;

do $$
begin
    begin
        insert into iam_staff_account (org_id, display_name, phone, password_hash)
        values (999999999, '约束测试账号', '19900000002', 'not-a-real-hash');
        raise exception '员工机构外键约束未生效';
    exception
        when foreign_key_violation then null;
    end;
    raise notice '员工机构外键约束生效';
end $$;

do $$
begin
    begin
        insert into iam_role (org_type, code, name, is_system)
        values ('platform', 'platform_admin', '重复系统角色', true);
        raise exception '系统角色部分唯一索引未生效';
    exception
        when unique_violation then null;
    end;
    raise notice '系统角色部分唯一索引生效';
end $$;

do $$
declare
    supplier_org bigint;
begin
    insert into iam_organization (org_type, name, status)
    values ('supplier', '约束测试供应商', 'active')
    returning id into supplier_org;
    insert into iam_supplier_category_authorization (org_id, category_code, status)
    values (supplier_org, 'accommodation', 'pending');
    begin
        insert into iam_supplier_category_authorization (org_id, category_code, status)
        values (supplier_org, 'accommodation', 'pending');
        raise exception '类别授权机构类别唯一约束未生效';
    exception
        when unique_violation then null;
    end;
    raise notice '类别授权机构类别唯一约束生效';
end $$;

do $$
begin
    begin
        insert into iam_visitor_status_record (visitor_id, action, reason, operator_staff_id)
        values (999999999, 'suspend', '约束测试', 999999999);
        raise exception '游客治理记录外键约束未生效';
    exception
        when foreign_key_violation then null;
    end;
    raise notice '游客治理记录外键约束生效';
end $$;

rollback;

-- 全部断言通过，脚本正常结束
