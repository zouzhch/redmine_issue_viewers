class CreateIssueViewers < ActiveRecord::Migration[7.2]
  def change
    create_table :issue_viewers do |t|
      t.integer :issue_id, null: false
      t.integer :user_id, null: false
      t.integer :created_by_id
      t.timestamps
    end

    add_index :issue_viewers, [:issue_id, :user_id], unique: true, name: 'index_issue_viewers_on_issue_and_user'
    add_index :issue_viewers, :user_id
    add_foreign_key :issue_viewers, :issues, column: :issue_id, on_delete: :cascade
    add_foreign_key :issue_viewers, :users,  column: :user_id,  on_delete: :cascade
  end
end
