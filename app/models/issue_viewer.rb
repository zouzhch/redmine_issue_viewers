class IssueViewer < ActiveRecord::Base
  belongs_to :issue
  belongs_to :user
  belongs_to :created_by, class_name: 'User', optional: true

  validates :issue_id, presence: true
  validates :user_id, presence: true
  validates :user_id, uniqueness: { scope: :issue_id }
end
