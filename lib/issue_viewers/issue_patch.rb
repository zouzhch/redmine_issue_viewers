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

        # 最终硬拦截，见 issue_viewers_deny_unauthorized_changes 的注释。
        before_save :issue_viewers_deny_unauthorized_changes
      end
    end

    module InstanceMethods
      # 单条记录级别的可见性判断。
      # 核心逻辑：只要当前用户在这个 issue 的额外查看名单里，
      # 就直接放行，完全不走 Redmine 原来的角色/权限判断。
      # 其余情况全部交还给 Redmine 原生逻辑（super），不做任何改动。
      def visible?(user = User.current)
        return true if user && user.logged? && extra_viewer_ids.include?(user.id)
        super
      end

      # Redmine 自身的 editable?（issues/show 页面"编辑"链接、部分视图）实际定义是
      #   attributes_editable?(user) || notes_addable?(user)
      # 我们统一覆盖 attributes_editable?（见下方），这里保留一层直接覆盖，
      # 确保对"额外查看名单里、非担当人"的用户，editable? 本身也直接是 false，
      # 不会因为他恰好有加评论权限而被判定成"可编辑"。
      def editable?(user = User.current)
        if user && user.logged? && extra_viewer_ids.include?(user.id)
          return originally_assigned_to_user?(user)
        end
        super
      end

      # 这才是 Redmine 真正的"字段可编辑"判断依据：
      #   - IssuesController#bulk_edit / #bulk_update 用它做硬性拦截
      #     （@issues.all?(&:attributes_editable?)，不通过直接 raise Unauthorized）；
      #   - 列表页 "..." 右键菜单里"编辑/跟踪器"等入口的显示与否，也是照这个来的。
      # 之前的版本一直在覆盖 editable?，但 Redmine 内部并不是通过 editable? 做这些判断的，
      # 这也是为什么之前状态/跟踪器还能被改的根本原因。这里改成正确的方法名。
      def attributes_editable?(user = User.current)
        if user && user.logged? && extra_viewer_ids.include?(user.id)
          return originally_assigned_to_user?(user)
        end
        super
      end

      # 判断“issue 在数据库里原本（本次保存之前）是否就分配给了这个用户”，
      # 同时兼容“分配给用户组、该用户是组成员”的情况。
      #
      # 关键点：这里刻意使用 *_in_database，读取的是持久化在数据库里的值，
      # 而不是这次请求里可能已经被改过、还没保存的 assigned_to_id。
      # 如果用当前值判断，用户只要在同一次提交里把担当者改成自己，
      # 判断时看到的就已经是新值了，等于自己给自己开后门——这是之前版本的漏洞，这里修掉。
      def originally_assigned_to_user?(user)
        return false unless user

        aid =
          if persisted? && respond_to?(:assigned_to_id_in_database)
            assigned_to_id_in_database
          else
            assigned_to_id
          end
        return false unless aid
        return true if aid == user.id

        principal = Principal.find_by(id: aid)
        principal.is_a?(Group) && principal.user_ids.include?(user.id)
      end

      # before_save 最终硬拦截：不管请求从哪条路径过来（详情页表单、批量修改、
      # 状态/跟踪器快速切换、甚至以后的 API 调用），只要发起人是"额外查看名单里、
      # 且【原本】不是这个 issue 的担当人"，并且这次保存确实改动了除时间戳/乐观锁
      # 以外的字段（包括试图把 assigned_to_id 改成自己这种操作本身），
      # 就直接报错、中止保存。
      # 用 originally_assigned_to_user? 而不是"当前值"，就是为了堵住"先把担当者
      # 改成自己，再顺便改别的"这种同一次提交里的绕过方式。
      def issue_viewers_deny_unauthorized_changes
        return true if new_record?

        user = User.current
        return true unless user && user.logged? && extra_viewer_ids.include?(user.id)
        return true if originally_assigned_to_user?(user)

        real_changes = changed_attribute_names_to_save - %w[updated_on lock_version]
        if real_changes.any?
          errors.add(:base, l(:label_issue_viewers_edit_denied))
          throw(:abort)
        end
        true
      end

      # 字段级兜底：把可写字段清空成 []。
      def safe_attribute_names(user = User.current)
        if user && user.logged? && extra_viewer_ids.include?(user.id) && !originally_assigned_to_user?(user)
          []
        else
          super
        end
      end

      # 状态流转走的是独立于 safe_attribute_names 的工作流权限机制。
      # 这里对受限用户，把"允许流转到的状态"收窄成"只有当前状态本身"。
      def new_statuses_allowed_to(user = User.current, include_default = false)
        if user && user.logged? && extra_viewer_ids.include?(user.id) && !originally_assigned_to_user?(user)
          [status].compact
        else
          super
        end
      end
    end

    module ClassMethods
      # 列表/查询级别的可见性 SQL 条件（用于 issue 列表、搜索、看板等场景）。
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
