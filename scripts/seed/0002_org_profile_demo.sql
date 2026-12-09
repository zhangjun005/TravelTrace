-- 机构资料与主页演示数据（FLOW-18、RULE-27）
-- 仅用于开发与演示数据库；数据全部虚构，禁止导入共享或压测环境。
-- 依赖：apps/api/seeds、scripts/seed/0001_identity_demo.sql 已执行，迁移版本 >= 0002。
-- 用法：psql -v ON_ERROR_STOP=1 "$DATABASE_URL" -f scripts/seed/0002_org_profile_demo.sql

begin;

-- 演示旅行社公开主页
insert into iam_org_public_profile (org_id, intro, contact_phone, contact_email, business_hours, service_area, updated_by_staff_id)
select o.id,
       '宜昌本地行程规划与报价的演示旅行社',
       '0717-0000000',
       'demo-agency@example.invalid',
       '周一至周五 09:00-18:00',
       '宜昌市及周边',
       (select s.id from iam_staff_account s where s.phone = '13800000001')
from iam_organization o
where o.org_type = 'agency' and o.name = '宜昌山水旅行社（演示）'
  and not exists (select 1 from iam_org_public_profile p where p.org_id = o.id);

-- 首次保存的修订快照
insert into iam_org_public_profile_revision (org_id, snapshot, changed_by_staff_id)
select p.org_id,
       jsonb_build_object(
           'intro', p.intro,
           'contact_phone', p.contact_phone,
           'contact_email', p.contact_email,
           'business_hours', p.business_hours,
           'service_area', p.service_area),
       p.updated_by_staff_id
from iam_org_public_profile p
join iam_organization o on o.id = p.org_id
where o.name = '宜昌山水旅行社（演示）'
  and not exists (select 1 from iam_org_public_profile_revision r where r.org_id = p.org_id);

-- 演示旅行社的资质变更申请（待审核，第 2 版）
insert into iam_org_qualification_version (org_id, version_no, status, legal_name, license_no, material, submitted_by_staff_id, submitted_at)
select o.id, 2, 'pending', '宜昌山水旅行社有限责任公司（演示变更）', 'DEMO-LICENSE-0002',
       jsonb_build_object('note', '虚构资质变更材料'),
       (select s.id from iam_staff_account s where s.phone = '13800000001'),
       now()
from iam_organization o
where o.org_type = 'agency' and o.name = '宜昌山水旅行社（演示）'
  and not exists (
      select 1 from iam_org_qualification_version v
      where v.org_id = o.id and v.status = 'pending'
  );

insert into sys_audit_log (actor_type, action, object_type, reason)
select 'system', 'demo.seed_org_profile', 'demo', '导入机构资料与主页演示数据'
where not exists (select 1 from sys_audit_log where action = 'demo.seed_org_profile');

commit;
