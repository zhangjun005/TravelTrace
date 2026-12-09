-- 机构资料与主页验证断言（验证记录 V-003）
-- 目标：服务器专用测试库，已执行 0001、0002 迁移与 apps/api/seeds。
-- 用法（纯 SQL，可由 psql 或其他客户端执行）：
--   psql -v ON_ERROR_STOP=1 "$DATABASE_URL" -f scripts/verify/0002_org_profile.sql
-- 每个写测试在独立事务内执行后回滚，避免测试间残留数据互相影响。

-- == 1 结构与迁移版本 ==
do $$
declare
    expected text[] := array[
        'iam_org_qualification_version', 'iam_org_public_profile', 'iam_org_public_profile_revision'
    ];
    missing text;
    column_count integer;
begin
    select string_agg(t, ', ') into missing
    from unnest(expected) t
    where to_regclass('public.' || t) is null;
    if missing is not null then
        raise exception '缺少表：%', missing;
    end if;
    select count(*) into column_count
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'iam_organization'
      and column_name = 'current_qualification_version_id';
    if column_count <> 1 then
        raise exception 'iam_organization 缺少 current_qualification_version_id 列';
    end if;
    select count(*) into column_count
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'iam_organization'
      and column_name = 'application_material';
    if column_count <> 0 then
        raise exception 'iam_organization.application_material 应已回填并删除';
    end if;
    raise notice '第二批表与机构指针列存在，旧列已移除';
end $$;

do $$
declare
    current_version bigint;
    is_dirty boolean;
begin
    select version, dirty into current_version, is_dirty
    from schema_migrations order by version desc limit 1;
    if current_version is null or current_version < 2 then
        raise exception '迁移版本应至少为 2，实际为 %', current_version;
    end if;
    if is_dirty then
        raise exception '迁移处于 dirty 状态';
    end if;
    raise notice '迁移版本=% 且 dirty=false', current_version;
end $$;

-- == 2 数据不变量 ==
do $$
declare
    n integer;
begin
    select count(*) into n
    from iam_organization o
    join iam_org_qualification_version v on v.id = o.current_qualification_version_id
    where v.org_id <> o.id or v.status <> 'approved';
    if n > 0 then
        raise exception '存在指向非本机构或未批准版本的当前版本指针，共 % 条', n;
    end if;

    select count(*) into n
    from (
        select org_id from iam_org_qualification_version
        where status = 'pending'
        group by org_id having count(*) > 1
    ) duplicated;
    if n > 0 then
        raise exception '存在多个待审核资质的机构，共 % 个', n;
    end if;
    raise notice '当前版本指针与待审唯一不变量成立';
end $$;

-- == 3 约束行为（每个断言独立事务，执行后回滚） ==
begin;
do $$
declare
    platform_org bigint;
begin
    select id into platform_org from iam_organization where org_type = 'platform' limit 1;
    insert into iam_org_qualification_version (org_id, version_no, status)
    values (platform_org, 1, 'approved');
    begin
        insert into iam_org_qualification_version (org_id, version_no, status)
        values (platform_org, 1, 'pending');
        raise exception '资质版本号唯一约束未生效';
    exception
        when unique_violation then null;
    end;
    raise notice '资质版本号唯一约束生效';
end $$;
rollback;

begin;
do $$
declare
    platform_org bigint;
begin
    select id into platform_org from iam_organization where org_type = 'platform' limit 1;
    insert into iam_org_qualification_version (org_id, version_no, status)
    values (platform_org, 2, 'pending');
    begin
        insert into iam_org_qualification_version (org_id, version_no, status)
        values (platform_org, 3, 'pending');
        raise exception '待审核唯一索引未生效';
    exception
        when unique_violation then null;
    end;
    raise notice '待审核唯一索引生效';
end $$;
rollback;

begin;
do $$
declare
    platform_org bigint;
begin
    select id into platform_org from iam_organization where org_type = 'platform' limit 1;
    begin
        insert into iam_org_qualification_version (org_id, version_no, status)
        values (platform_org, 4, 'unknown-status');
        raise exception '资质状态 check 约束未生效';
    exception
        when check_violation then null;
    end;
    raise notice '资质状态 check 约束生效';
end $$;
rollback;

begin;
do $$
declare
    platform_org bigint;
begin
    select id into platform_org from iam_organization where org_type = 'platform' limit 1;
    begin
        update iam_organization set current_qualification_version_id = 999999999 where id = platform_org;
        raise exception '当前资质版本外键未生效';
    exception
        when foreign_key_violation then null;
    end;
    raise notice '当前资质版本外键生效';
end $$;
rollback;

begin;
do $$
declare
    platform_org bigint;
begin
    select id into platform_org from iam_organization where org_type = 'platform' limit 1;
    insert into iam_org_public_profile (org_id, intro) values (platform_org, '验证脚本主页');
    begin
        insert into iam_org_public_profile (org_id, intro) values (platform_org, '重复主页');
        raise exception '公开资料主键唯一约束未生效';
    exception
        when unique_violation then null;
    end;
    raise notice '公开资料主键唯一约束生效';
end $$;
rollback;

begin;
do $$
begin
    begin
        insert into iam_org_public_profile_revision (org_id, snapshot)
        values (999999999, '{}'::jsonb);
        raise exception '公开资料修订外键未生效';
    exception
        when foreign_key_violation then null;
    end;
    raise notice '公开资料修订外键生效';
end $$;
rollback;

begin;
do $$
declare
    platform_org bigint;
    version_id bigint;
    current_no integer;
    current_status text;
begin
    select id into platform_org from iam_organization where org_type = 'platform' limit 1;
    insert into iam_org_qualification_version (org_id, version_no, status, legal_name)
    values (platform_org, 5, 'pending', '验证脚本法定名称')
    returning id into version_id;
    update iam_org_qualification_version
    set status = 'approved', reviewed_at = now()
    where id = version_id and status = 'pending';
    update iam_organization
    set current_qualification_version_id = version_id
    where id = platform_org;
    select v.version_no, v.status into current_no, current_status
    from iam_organization o
    join iam_org_qualification_version v on v.id = o.current_qualification_version_id
    where o.id = platform_org;
    if current_no <> 5 or current_status <> 'approved' then
        raise exception '批准流程结果不符合预期: version_no=% status=%', current_no, current_status;
    end if;
    raise notice '提交、批准与更新当前版本流程生效';
end $$;
rollback;

-- 全部断言通过，脚本正常结束
