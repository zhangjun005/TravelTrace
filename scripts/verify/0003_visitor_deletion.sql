-- 游客注销与个人资料生命周期验证断言（验证记录 V-004）
-- 目标：服务器专用测试库，已执行 0001-0003 迁移与 apps/api/seeds。
-- 用法（纯 SQL，可由 psql 或其他客户端执行）：
--   psql -v ON_ERROR_STOP=1 "$DATABASE_URL" -f scripts/verify/0003_visitor_deletion.sql
-- 写测试在回滚事务内执行，不保留测试数据；任一断言失败即非零退出。

-- == 1 结构与迁移版本 ==
do $$
declare
    nullable_state text;
    has_column integer;
begin
    if to_regclass('public.iam_visitor_deletion_request') is null then
        raise exception '缺少表 iam_visitor_deletion_request';
    end if;
    select c.is_nullable into nullable_state
    from information_schema.columns c
    where c.table_schema = 'public' and c.table_name = 'iam_visitor_account' and c.column_name = 'phone';
    if nullable_state is distinct from 'YES' then
        raise exception 'iam_visitor_account.phone 应允许为空以支持匿名化';
    end if;
    select c.is_nullable into nullable_state
    from information_schema.columns c
    where c.table_schema = 'public' and c.table_name = 'iam_visitor_account' and c.column_name = 'password_hash';
    if nullable_state is distinct from 'YES' then
        raise exception 'iam_visitor_account.password_hash 应允许为空以支持匿名化';
    end if;
    select count(*) into has_column
    from information_schema.columns
    where table_schema = 'public' and table_name = 'iam_visitor_account' and column_name = 'deleted_at';
    if has_column <> 1 then
        raise exception 'iam_visitor_account 缺少 deleted_at 列';
    end if;
    raise notice '注销申请表与匿名化列均存在';
end $$;

do $$
declare
    current_version bigint;
    is_dirty boolean;
begin
    select version, dirty into current_version, is_dirty
    from schema_migrations order by version desc limit 1;
    if current_version is null or current_version < 3 then
        raise exception '迁移版本应至少为 3，实际为 %', current_version;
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
    from (
        select visitor_id from iam_visitor_deletion_request
        where status = 'processing'
        group by visitor_id having count(*) > 1
    ) duplicated;
    if n > 0 then
        raise exception '存在多个处理中注销申请的游客，共 % 个', n;
    end if;

    select count(*) into n
    from iam_visitor_account
    where deleted_at is not null and status <> 'disabled';
    if n > 0 then
        raise exception '存在已记录注销时间但仍启用的游客账号，共 % 条', n;
    end if;
    raise notice '处理中唯一与注销状态不变量成立';
end $$;

-- == 3 约束与流程（事务内测试后回滚） ==
begin;

do $$
declare
    visitor_id bigint;
begin
    insert into iam_visitor_account (display_name, phone, password_hash)
    values ('验证注销游客', '19900003001', 'not-a-real-hash')
    returning id into visitor_id;
    insert into iam_visitor_deletion_request (visitor_id) values (visitor_id);
    begin
        insert into iam_visitor_deletion_request (visitor_id) values (visitor_id);
        raise exception '处理中注销申请唯一索引未生效';
    exception
        when unique_violation then null;
    end;
    raise notice '处理中注销申请唯一索引生效';
end $$;

do $$
declare
    visitor_id bigint;
begin
    insert into iam_visitor_account (display_name, phone, password_hash)
    values ('验证注销游客', '19900003002', 'not-a-real-hash')
    returning id into visitor_id;
    begin
        insert into iam_visitor_deletion_request (visitor_id, status)
        values (visitor_id, 'unknown-status');
        raise exception '注销申请状态 check 约束未生效';
    exception
        when check_violation then null;
    end;
    raise notice '注销申请状态 check 约束生效';
end $$;

do $$
begin
    begin
        insert into iam_visitor_deletion_request (visitor_id) values (999999999);
        raise exception '注销申请游客外键未生效';
    exception
        when foreign_key_violation then null;
    end;
    raise notice '注销申请游客外键生效';
end $$;

do $$
declare
    visitor_id bigint;
begin
    insert into iam_visitor_account (display_name, phone, password_hash)
    values ('验证注销游客', '19900003003', 'not-a-real-hash')
    returning id into visitor_id;
    begin
        update iam_visitor_account set deleted_at = now() where id = visitor_id;
        raise exception '注销时间与账号状态 check 约束未生效';
    exception
        when check_violation then null;
    end;
    raise notice '注销时间与账号状态 check 约束生效';
end $$;

do $$
declare
    visitor_id bigint;
    request_id bigint;
    requested_status text;
    visitor_phone text;
    visitor_status text;
    visitor_deleted_at timestamptz;
begin
    insert into iam_visitor_account (display_name, phone, email, password_hash)
    values ('验证注销游客', '19900003004', 'delete@example.invalid', 'not-a-real-hash')
    returning id into visitor_id;
    insert into iam_visitor_deletion_request (visitor_id)
    values (visitor_id) returning id into request_id;
    update iam_visitor_deletion_request
    set status = 'completed', completed_at = now(),
        disposition = '{"anonymized":["display_name","phone","email","password_hash"]}'::jsonb,
        retention_plan = '{"basis":"最小必要","expiry":"待上线前核实"}'::jsonb
    where id = request_id and status = 'processing';
    update iam_visitor_account v
    set display_name = '已注销用户', phone = null, email = null, password_hash = null,
        status = 'disabled', deleted_at = now()
    where v.id = visitor_id and v.deleted_at is null;

    select r.status into requested_status
    from iam_visitor_deletion_request r where r.id = request_id;
    select v.phone, v.status, v.deleted_at into visitor_phone, visitor_status, visitor_deleted_at
    from iam_visitor_account v where v.id = visitor_id;
    if requested_status <> 'completed' then
        raise exception '注销申请应已完成，实际为 %', requested_status;
    end if;
    if visitor_phone is not null or visitor_status <> 'disabled' or visitor_deleted_at is null then
        raise exception '匿名化结果不符合预期: phone=% status=% deleted_at=%', visitor_phone, visitor_status, visitor_deleted_at;
    end if;
    raise notice '完成注销与匿名化流程生效';
end $$;

do $$
begin
    begin
        insert into iam_visitor_account (display_name, phone, password_hash, status)
        values ('匿名一', null, null, 'disabled');
        insert into iam_visitor_account (display_name, phone, password_hash, status)
        values ('匿名二', null, null, 'disabled');
    exception
        when unique_violation then
            raise exception '匿名化后多个空手机号不应触发唯一冲突';
    end;
    raise notice '匿名化后多个空手机号可共存';
end $$;

rollback;

-- 全部断言通过，脚本正常结束
