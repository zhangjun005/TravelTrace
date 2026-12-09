-- 回滚第二批切片：机构资料与主页
-- 注意：application_material 列可恢复，但回填到版本表的数据不会写回该列。

drop trigger if exists trg_iam_org_public_profile_touch_updated_at on iam_org_public_profile;
drop trigger if exists trg_iam_org_qualification_version_touch_updated_at on iam_org_qualification_version;

drop table if exists iam_org_public_profile_revision;
drop table if exists iam_org_public_profile;

alter table if exists iam_organization drop column if exists current_qualification_version_id;
alter table if exists iam_organization add column if not exists application_material jsonb;

drop table if exists iam_org_qualification_version;
