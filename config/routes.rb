post   'issues/:issue_id/issue_viewers',      to: 'issue_viewers#create',  as: 'issue_issue_viewers'
delete 'issues/:issue_id/issue_viewers/:id',   to: 'issue_viewers#destroy', as: 'issue_issue_viewer'
