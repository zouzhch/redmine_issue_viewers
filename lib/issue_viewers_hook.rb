class IssueViewersHook < Redmine::Hook::ViewListener
  # issues/show.html.erb 底部的标准 hook 点
  render_on :view_issues_show_details_bottom, partial: 'issue_viewers/issue_viewers_box'
end
