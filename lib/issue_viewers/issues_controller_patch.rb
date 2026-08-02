module IssueViewers
  module IssuesControllerPatch
    def self.included(base)
      base.class_eval do
        prepend InstanceMethods
      end
    end

    module InstanceMethods
      # find_issues 是 bulk_edit / bulk_update （列表页右键菜单里的批量修改，
      # 包括状态、トラッカー、優先度、担当者、進捗率等）共用的前置方法。
      # Redmine 原生在这里只检查"当前用户在这个/这些 issue 所在项目里有没有编辑权限"，
      # 是项目级判断，不会去看单条 issue 的 editable? 状态。
      #
      # 这里在 super 跑完、@issues 已经加载好之后，
      # 只要其中有一条 issue 对当前用户来说是不可编辑的（即 issue.editable? 为 false），
      # 就直接 403，阻止整个批量操作——哪怕勾选的 issue 里只有一条是"额外查看权限、非担当人"的。
      def find_issues
        super
        if @issues.present? && @issues.any? { |i| !i.editable?(User.current) }
          render_403
          false
        end
      end
    end
  end
end

unless IssuesController.included_modules.include?(IssueViewers::IssuesControllerPatch)
  IssuesController.send(:include, IssueViewers::IssuesControllerPatch)
end
