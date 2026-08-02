# redmine_issue_viewers

在**不修改 Redmine 原有权限体系**（角色、issue 可见性设置、私有 issue 逻辑等一律保持原样）的前提下，
允许对某个具体 issue 单独指定"可查看当前issue的用户"，这些用户即使原本没有权限看到该 issue（角色可见性是"仅自己"、项目不是他所在的、issue 被标为 private……），也能直接看到这一条 issue。

## 原理

- 新增一张 `issue_viewers` 表，记录 `(issue_id, user_id)`。
- 通过 Ruby `Module#prepend` 包一层 `Issue#visible?` 和 `Issue.visible_condition`：
  - 如果当前用户在某 issue 的 `issue_viewers` 名单里 → 直接返回可见，不再走 Redmine 原生判断。
  - 否则完全 `super`，交还给 Redmine 原生逻辑，不做任何改动。
- 新增一个独立权限 `manage_issue_viewers`（默认所有角色都不勾选，需要管理员自己去
  「管理 → 角色和权限」里手动为需要的角色打开），用来控制"谁能给 issue 指定额外查看人"。
- 在 issue 详情页（`view_issues_show_details_bottom` hook）插入一个小框，
  有权限的人可以在里面勾选项目成员，加入/移除额外查看名单。

这样做的好处：**完全不触碰 Redmine 原生的角色权限表、issue 可见性配置**，只是叠加了一层"白名单"，
出问题时卸载插件、删掉这张表即可完全恢复原状。

## 安装

1. 把整个 `redmine_issue_viewers` 目录拷到 Redmine 的 `plugins/` 目录下
   （Docker 场景可以在 Dockerfile 里 `COPY` 进去，或者用 volume 挂载）。

2. 进容器执行迁移：

```bash
docker exec -it <你的redmine容器> bash
cd /usr/src/redmine   # 视你的镜像实际路径而定
bundle exec rake redmine:plugins:migrate NAME=redmine_issue_viewers RAILS_ENV=production
```

3. 重启容器（或 `touch tmp/restart.txt`）。

4. 登录管理员账号 → 管理 → 角色和权限 → 找到你想授权的角色（比如"项目经理"）→
   勾选新出现的「管理 issue 的额外查看名单」权限 → 保存。

5. 打开任意 issue 详情页，有权限的用户会在页面底部看到「额外可查看人」小框，
   从下拉多选框里选项目成员点"添加"即可。

## 关于"额外查看权限"用户的编辑权限

从 0.4.0 版本开始，被加入某个 issue「额外查看名单」的用户，对**这一条 issue**默认是只读的：

- 如果这个 issue 的担当人（分配对象）正好是他本人 → 允许编辑。
- 否则一律不能编辑 —— 哪怕他所在的角色本身勾选了"编辑问题"权限也不行。
- 这个判断只对"通过额外查看名单获得可见性的用户"生效，其他正常项目成员的编辑权限完全不受影响。

实现方式跟 `visible?` 的思路完全对称：`Issue#editable?` 被 patch 成"只要在额外查看名单里，
就以是否为担当人为唯一判断依据，不看角色权限"。也就是说，如果这个 issue 恰好分配给了他，
即使他所在角色没有编辑权限，插件也会强制放行编辑——这是为了让"担当人一定能处理自己的任务"，
跟"给他看，但看了不代表能改"这两条规则保持一致的设计。

## 可以根据实际情况确认/调整的地方

- **谁能被加进名单**：当前实现限制只能选"该 issue 所属项目的成员"（对应你说的"项目组的某些成员"）。
  如果要支持跨项目的任意用户，把 `IssueViewersController#create` 里
  `allowed_ids = @issue.project.users.pluck(:id)` 换成 `User.active.pluck(:id)` 即可。

- **是否要绕过私有项目的准入**：目前的 override 只处理"issue 本身可不可见"，
  没有单独处理"用户是不是私有项目的成员"这一层。实测下来 `IssuesController#show`
  的鉴权只依赖 `@issue.visible?`，所以非项目成员按当前实现也能直接打开这一条 issue 的 URL。
  如果业务上不希望完全绕过"进项目"这层限制，需要在 `IssuesController` 层再加一道检查。
  
- **列表页/看板/搜索**：`visible_condition` 也一并 patch 了，所以被授权的 issue
  理论上也会出现在该用户的 issue 列表、全局搜索结果里，而不只是能直接打开详情页 URL。
  
- **权限收回**：删除 `issue_viewers` 表里对应记录，或者直接卸载插件即可完全恢复原状。

## 兼容性

按 Redmine 6.1.2 / Rails 7.2.3 / PostgreSQL 编写，`requires_redmine >= 5.0.0`。
用了 `Module#prepend` 而不是老式 `alias_method_chain`，属于目前 Redmine 官方推荐的插件 patch 方式。
