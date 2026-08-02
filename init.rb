require 'redmine'

# 核心 monkey patch（Issue#visible? / Issue.visible_condition）
# 用 to_prepare 保证在开发环境自动重载、生产环境正常加载
Rails.application.config.to_prepare do
  require_dependency File.expand_path('../lib/issue_viewers/issue_patch.rb', __FILE__)
  require_dependency File.expand_path('../lib/issue_viewers/issues_controller_patch.rb', __FILE__)
end

# 视图 hook（往 issue 详情页插入一个"额外可查看人"小框）
require File.expand_path('../lib/issue_viewers_hook.rb', __FILE__)

Redmine::Plugin.register :redmine_issue_viewers do
  name 'Redmine Issue Extra Viewers plugin'
  author 'Your Team'
  description '在不改变 Redmine 原生权限体系的前提下，为单个 issue 单独指定额外可查看的用户（无视原有角色/权限限制）'
  version '0.7.0'
  url 'https://example.com'
  author_url 'https://example.com'

  requires_redmine :version_or_higher => '5.0.0'

  # 新增一个独立权限：谁能"管理某个 issue 的额外查看名单"
  # 默认不给任何角色勾选，管理员自己去 角色和权限 里手动开启，
  # 这样就不会动到现有角色的任何既有权限配置。
  permission :manage_issue_viewers,
             { :issue_viewers => [:create, :destroy] },
             :require => :member
end
