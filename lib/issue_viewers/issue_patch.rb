module IssueViewers
  module IssuePatch
    def self.included(base)
      base.class_eval do
        has_many :issue_viewers, dependent: :destroy
        has_many :extra_viewers, through: :issue_viewers, source: :user

        prepend InstanceMethods

        class << self
          prepend ClassMethods
        end
      end
    end

    module InstanceMethods
      # 单条记录级别的可见性判断。
      # 核心逻辑：只要当前用户在这个 issue 的额外查看名单里，
      # 就直接放行，完全不走 Redmine 原来的角色/权限判断，
      # 从而做到"不管他本来是否有权限"。
      # 其余情况全部交还给 Redmine 原生逻辑（super），不做任何改动。
      def visible?(user = User.current)
        return true if user && user.logged? && extra_viewer_ids.include?(user.id)
        super
      end
    end

    module ClassMethods
      # 列表/查询级别的可见性 SQL 条件（用于 issue 列表、搜索、看板等场景）。
      # 在原有 SQL 基础上用 OR 追加一个子查询：
      # 只要 issue.id 落在该用户的额外查看名单里，也算可见。
      def visible_condition(user, options = {})
        base_sql = super

        if user && user.respond_to?(:logged?) && user.logged?
          uid = user.id.to_i
          "((#{base_sql}) OR (#{table_name}.id IN (" \
            "SELECT issue_viewers.issue_id FROM issue_viewers WHERE issue_viewers.user_id = #{uid}" \
          ")))"
        else
          base_sql
        end
      end
    end
  end
end

unless Issue.included_modules.include?(IssueViewers::IssuePatch)
  Issue.send(:include, IssueViewers::IssuePatch)
end
