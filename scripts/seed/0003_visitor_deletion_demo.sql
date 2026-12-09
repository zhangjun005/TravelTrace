-- 游客注销演示数据（FLOW-22、RULE-32）
-- 仅用于开发与演示数据库；数据全部虚构，禁止导入共享或压测环境。
-- 依赖：apps/api/seeds、scripts/seed/0001_identity_demo.sql 已执行，迁移版本 >= 0003。
-- 用法：psql -v ON_ERROR_STOP=1 "$DATABASE_URL" -f scripts/seed/0003_visitor_deletion_demo.sql

begin;

-- 演示游客发起注销申请（处理中）；完成与匿名化由验证脚本在回滚事务中覆盖
insert into iam_visitor_deletion_request (visitor_id)
select v.id
from iam_visitor_account v
where v.phone = '13800000011'
  and not exists (
      select 1 from iam_visitor_deletion_request r
      where r.visitor_id = v.id and r.status = 'processing'
  );

insert into sys_audit_log (actor_type, action, object_type, reason)
select 'system', 'demo.seed_visitor_deletion', 'demo', '导入游客注销演示数据'
where not exists (select 1 from sys_audit_log where action = 'demo.seed_visitor_deletion');

commit;
