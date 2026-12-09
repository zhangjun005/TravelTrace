-- 最小关联演示数据：身份、机构与访问基础（FLOW-01、RULE-15 的首批关联样例）
-- 仅用于开发与演示数据库；数据全部虚构，账号口令为演示用途，禁止导入共享或压测环境。
-- 依赖：apps/api/seeds 已执行（服务类别、系统角色、平台运营机构），迁移版本 >= 0002。
-- 用法：显式指定目标库后执行，例如
--   psql -v ON_ERROR_STOP=1 "$DATABASE_URL" -f scripts/seed/0001_identity_demo.sql
-- 演示账号（仅演示）：13800000001 旅行社管理员、13800000002 供应商管理员、
-- 13800000011 游客；口令 Demo-Pass-123。

begin;

insert into iam_organization (org_type, name, status, applied_at, reviewed_by_staff_id, reviewed_at, review_comment)
select 'agency', '宜昌山水旅行社（演示）', 'active',
       now(),
       (select s.id
          from iam_staff_account s
          join iam_organization po on po.id = s.org_id and po.org_type = 'platform'
          join iam_staff_role sr on sr.staff_id = s.id
          join iam_role r on r.id = sr.role_id and r.code = 'platform_admin'
         order by s.id
         limit 1),
       now(), '演示数据初始化'
where not exists (
    select 1 from iam_organization where org_type = 'agency' and name = '宜昌山水旅行社（演示）'
);

insert into iam_organization (org_type, name, status, applied_at, reviewed_by_staff_id, reviewed_at, review_comment)
select 'supplier', '恩施清江住宿（演示）', 'active',
       now(),
       (select s.id
          from iam_staff_account s
          join iam_organization po on po.id = s.org_id and po.org_type = 'platform'
          join iam_staff_role sr on sr.staff_id = s.id
          join iam_role r on r.id = sr.role_id and r.code = 'platform_admin'
         order by s.id
         limit 1),
       now(), '演示数据初始化'
where not exists (
    select 1 from iam_organization where org_type = 'supplier' and name = '恩施清江住宿（演示）'
);

-- 首次入驻资质：每个演示机构第 1 版已批准
insert into iam_org_qualification_version (org_id, version_no, status, legal_name, material, submitted_at, reviewed_by_staff_id, reviewed_at, review_comment)
select o.id, 1, 'approved', o.name,
       jsonb_build_object('contact_name', '演示联系人', 'note', '虚构资质材料'),
       now(),
       (select s.id
          from iam_staff_account s
          join iam_organization po on po.id = s.org_id and po.org_type = 'platform'
          join iam_staff_role sr on sr.staff_id = s.id
          join iam_role r on r.id = sr.role_id and r.code = 'platform_admin'
         order by s.id
         limit 1),
       now(), '演示数据初始化'
from iam_organization o
where o.name in ('宜昌山水旅行社（演示）', '恩施清江住宿（演示）')
  and not exists (
      select 1 from iam_org_qualification_version v where v.org_id = o.id
  );

update iam_organization o
set current_qualification_version_id = v.id
from iam_org_qualification_version v
where v.org_id = o.id
  and v.version_no = 1
  and v.status = 'approved'
  and o.current_qualification_version_id is null;

insert into iam_staff_account (org_id, display_name, phone, password_hash)
select o.id, '演示旅行社管理员', '13800000001', '$2a$10$/GPH4RPe.GpwlMZIKpt7r.XesiQP8g09Q.c7tg/VhvTQAN07UJn5O'
from iam_organization o
where o.org_type = 'agency' and o.name = '宜昌山水旅行社（演示）'
  and not exists (select 1 from iam_staff_account s where s.phone = '13800000001');

insert into iam_staff_account (org_id, display_name, phone, password_hash)
select o.id, '演示供应商管理员', '13800000002', '$2a$10$/GPH4RPe.GpwlMZIKpt7r.XesiQP8g09Q.c7tg/VhvTQAN07UJn5O'
from iam_organization o
where o.org_type = 'supplier' and o.name = '恩施清江住宿（演示）'
  and not exists (select 1 from iam_staff_account s where s.phone = '13800000002');

insert into iam_visitor_account (display_name, phone, password_hash)
select '演示游客', '13800000011', '$2a$10$/GPH4RPe.GpwlMZIKpt7r.XesiQP8g09Q.c7tg/VhvTQAN07UJn5O'
where not exists (select 1 from iam_visitor_account v where v.phone = '13800000011');

insert into iam_staff_role (staff_id, role_id)
select s.id, r.id
from iam_staff_account s
join iam_organization o on o.id = s.org_id
join iam_role r
    on r.org_id is null
   and r.org_type = o.org_type
   and r.code = case o.org_type
                   when 'agency' then 'agency_admin'
                   else 'supplier_admin'
               end
where s.phone in ('13800000001', '13800000002')
on conflict do nothing;

insert into iam_supplier_category_authorization (org_id, category_code, status, material, submitted_by_staff_id, submitted_at, reviewed_by_staff_id, reviewed_at, review_comment)
select o.id, 'accommodation', 'authorized',
       jsonb_build_object('note', '虚构住宿资质材料'),
       (select s.id from iam_staff_account s where s.phone = '13800000002'),
       now(),
       (select s.id
          from iam_staff_account s
          join iam_organization po on po.id = s.org_id and po.org_type = 'platform'
          join iam_staff_role sr on sr.staff_id = s.id
          join iam_role r on r.id = sr.role_id and r.code = 'platform_admin'
         order by s.id
         limit 1),
       now(), '演示数据初始化'
from iam_organization o
where o.org_type = 'supplier' and o.name = '恩施清江住宿（演示）'
  and not exists (
      select 1 from iam_supplier_category_authorization a
      where a.org_id = o.id and a.category_code = 'accommodation'
  );

insert into sys_audit_log (actor_type, action, object_type, reason)
select 'system', 'demo.seed_identity', 'demo', '导入身份、机构与访问基础演示数据'
where not exists (select 1 from sys_audit_log where action = 'demo.seed_identity');

commit;
