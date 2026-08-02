class IssueViewersController < ApplicationController
  before_action :find_issue
  before_action :authorize_manage

  def create
    user_ids = Array(params[:user_ids]).map(&:to_i).reject(&:zero?)

    # 安全限制：只允许把"该 issue 所属项目的成员"加入额外查看名单，
    # 对应你需求里的"项目组的某些成员"。如果你确实需要跨项目任意用户，
    # 把下面这行的 project.users 换成 User.active 即可。
    allowed_ids = @issue.project.users.pluck(:id)

    (user_ids & allowed_ids).each do |uid|
      IssueViewer.find_or_create_by(issue_id: @issue.id, user_id: uid) do |iv|
        iv.created_by_id = User.current.id
      end
    end

    respond_to do |format|
      format.html { redirect_to issue_path(@issue) }
    end
  end

  def destroy
    IssueViewer.where(issue_id: @issue.id, user_id: params[:id]).destroy_all

    respond_to do |format|
      format.html { redirect_to issue_path(@issue) }
    end
  end

  private

  def find_issue
    @issue = Issue.find(params[:issue_id])
    @project = @issue.project
  rescue ActiveRecord::RecordNotFound
    render_404
  end

  def authorize_manage
    deny_access unless User.current.allowed_to?(:manage_issue_viewers, @project)
  end
end
