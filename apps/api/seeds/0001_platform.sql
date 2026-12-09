-- 幂等种子：服务类别、系统角色、首批权限与角色权限
-- 不写入任何密钥或固定口令哈希；平台首位管理员由 cmd/seed 运行时创建

insert into ref_service_category (code, name, sort_order) values
    ('accommodation', '住宿', 10),
    ('attraction', '景区', 20),
    ('catering', '餐饮', 30),
    ('transport', '交通', 40),
    ('guide', '导游讲解', 50)
on conflict do nothing;

insert into iam_permission (code, name, module, description) values
    ('iam.member.manage', '机构成员管理', 'iam', '管理本机构员工账号与角色分配'),
    ('iam.role.read', '角色查看', 'iam', '查看本机构角色与权限'),
    ('iam.organization.review', '机构入驻审核', 'iam', '审核机构入驻、停用与恢复'),
    ('iam.supplier.category.review', '供应商类别审核', 'iam', '审核、撤销与重审供应商服务类别'),
    ('iam.visitor.account.govern', '游客账号治理', 'iam', '停用或恢复游客账号并记录原因'),
    ('sys.audit.read', '审计查看', 'sys', '按治理权限查看审计记录')
on conflict do nothing;

insert into iam_role (org_type, code, name, description, is_system) values
    ('platform', 'platform_admin', '平台管理员', '平台运营机构管理员', true),
    ('platform', 'platform_staff', '平台员工', '平台治理与审核员工', true),
    ('agency', 'agency_admin', '旅行社管理员', '旅行社机构管理员', true),
    ('agency', 'agency_staff', '旅行社员工', '按授权操作的旅行社员工', true),
    ('supplier', 'supplier_admin', '供应商管理员', '服务供应商机构管理员', true),
    ('supplier', 'supplier_staff', '供应商员工', '按授权操作的服务供应商员工', true)
on conflict do nothing;

insert into iam_role_permission (role_id, permission_code)
select r.id, p.permission_code
from iam_role r
join (values
    ('platform_admin', 'iam.member.manage'),
    ('platform_admin', 'iam.role.read'),
    ('platform_admin', 'iam.organization.review'),
    ('platform_admin', 'iam.supplier.category.review'),
    ('platform_admin', 'iam.visitor.account.govern'),
    ('platform_admin', 'sys.audit.read'),
    ('platform_staff', 'iam.role.read'),
    ('platform_staff', 'iam.organization.review'),
    ('platform_staff', 'iam.supplier.category.review'),
    ('platform_staff', 'iam.visitor.account.govern'),
    ('platform_staff', 'sys.audit.read'),
    ('agency_admin', 'iam.member.manage'),
    ('agency_admin', 'iam.role.read'),
    ('agency_staff', 'iam.role.read'),
    ('supplier_admin', 'iam.member.manage'),
    ('supplier_admin', 'iam.role.read'),
    ('supplier_staff', 'iam.role.read')
) as p(role_code, permission_code) on r.code = p.role_code
where r.org_id is null
on conflict do nothing;

insert into iam_organization (org_type, name, status)
select 'platform', 'TravelTrace 平台运营', 'active'
where not exists (
    select 1 from iam_organization where org_type = 'platform'
);
