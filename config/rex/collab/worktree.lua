-- Open Worktree…: one picker over the focused pane's repository.
--
--   worktree        open it in a tab, or show the tab already open for it
--   pull request    check it out, in a new worktree or in this checkout
--   branch          the same, for a local or remote branch
--
-- New worktrees go in WORKTREES/<project>/<branch>. Switching this checkout
-- is refused while it has uncommitted changes to tracked files.

local pane = require("collab.pane")

local NAME = "open_worktree"
local WORKTREES = (os.getenv("HOME") or "") .. "/.rex/worktrees"
local PR_LIMIT = 50

local function fail(message) pane.fail(NAME, message) end

local function lines(text)
  local list = {}
  for line in (text or ""):gmatch("[^\r\n]+") do list[#list + 1] = line end
  return list
end

local function worktrees(root)
  local out, err = pane.git(root, "worktree", "list", "--porcelain")
  if out == nil then return nil, err end
  local list = {}
  -- Keep gsub's result in a local: chaining it into :gmatch makes
  -- gopher-lua panic.
  local text = out:gsub("\r", "")
  text = text .. "\n"
  for entry in text:gmatch("(.-)\n\n") do
    local path = entry:match("^worktree ([^\n]+)")
    if path then
      list[#list + 1] = {
        path = path,
        branch = entry:match("\nbranch refs/heads/([^\n]+)"),
        head = entry:match("\nHEAD (%x+)"),
        prunable = entry:find("\nprunable", 1, true) ~= nil,
      }
    end
  end
  return list
end

-- pull_requests lists the open pull requests, or an empty list when gh is
-- missing, signed out, or the repository is not on GitHub.
local function pull_requests(root)
  local r = rex.exec({
    "gh", "pr", "list", "--state", "open", "--limit", tostring(PR_LIMIT),
    "--json", "number,title,headRefName,author,isDraft",
  }, { cwd = root, timeout = 10 })
  if r == nil or not r.ok then return {} end
  local prs = rex.json.decode(r.stdout)
  return type(prs) == "table" and prs or {}
end

-- is_clean says whether the checkout has no uncommitted changes to tracked
-- files. Untracked files survive a switch, so they do not count.
local function is_clean(dir)
  local out = pane.git(dir, "status", "--porcelain", "--untracked-files=no")
  return out ~= nil and pane.trim(out) == ""
end

local function sep(kind, value) return kind .. "\0" .. value end
local function unsep(id) return id:match("^(%a+)%z(.*)$") end

---------------------------------------------------------------------------
-- Picker rows
---------------------------------------------------------------------------

local function rows(root)
  local trees, err = worktrees(root)
  if trees == nil then fail(err) end

  local items, info = {}, {}
  local checked_out = {} -- branch -> worktree path
  for _, tree in ipairs(trees) do
    if tree.branch then checked_out[tree.branch] = tree.path end
  end
  -- A pull request's branch is listed once, as the pull request.
  local prs, pr_of = pull_requests(root), {}
  for _, pr in ipairs(prs) do pr_of[pr.headRefName] = pr end

  local function add(id, item, data)
    item.id = id
    items[#items + 1] = item
    info[id] = data
  end

  local function pr_title(pr) return "#" .. tostring(pr.number) .. " " .. pr.title end
  local function pr_tags(pr)
    local author = type(pr.author) == "table" and pr.author.login or ""
    return (pr.isDraft and "draft · " or "") .. "@" .. author .. " · " .. pr.headRefName
  end

  for _, tree in ipairs(trees) do
    if tree.path ~= root and not tree.prunable then
      local name = tree.branch or ("detached " .. (tree.head or ""):sub(1, 7))
      local pr = tree.branch and pr_of[tree.branch]
      add(sep("wt", tree.path), {
        title = pr and pr_title(pr) or name,
        subtitle = "worktree · " .. (pr and pr_tags(pr) or pane.short(tree.path)),
        icon = "folder",
      }, { path = tree.path, name = name })
    end
  end

  for _, pr in ipairs(prs) do
    if not checked_out[pr.headRefName] then
      local number = tostring(pr.number)
      add(sep("pr", number), {
        title = pr_title(pr), subtitle = "pull request · " .. pr_tags(pr), icon = "tag",
      }, { pr = number, name = pr.headRefName })
    end
  end

  local locals = {}
  local out = pane.git(root, "for-each-ref", "--sort=-committerdate",
    "--format=%(refname:short)", "refs/heads")
  for _, name in ipairs(lines(out)) do
    locals[name] = true
    if not checked_out[name] and not pr_of[name] then
      add(sep("br", name), { title = name, subtitle = "branch", icon = "branch" }, { branch = name, name = name })
    end
  end

  out = pane.git(root, "for-each-ref", "--sort=-committerdate",
    "--format=%(refname:short)", "refs/remotes")
  for _, ref in ipairs(lines(out)) do
    local name = ref:match("^[^/]+/(.+)$")
    if name and name ~= "HEAD" and not locals[name] and not checked_out[name] and not pr_of[name] then
      add(sep("rb", ref), { title = name, subtitle = "remote · " .. ref, icon = "globe" },
        { branch = name, remote = ref, name = name })
    end
  end

  return items, info
end

---------------------------------------------------------------------------
-- Opening
---------------------------------------------------------------------------

local function open_tab(ctx, project, path, name)
  local label = project .. ":" .. name
  local _, _, view = pane.blocks(ctx.session_id)
  for _, window in ipairs(view and view.windows or {}) do
    if window.label == label then
      rex.session.focus_window({ session_id = ctx.session_id, window_id = window.window_id })
      return "focused " .. label
    end
  end
  local created, err = rex.session.new_window({
    session_id = ctx.session_id,
    window_label = label,
    focus = true,
    layout = rex.layout.block({
      flavor = "com.superlogical.terminal.shell",
      options = { cwd = path },
    }),
  })
  if created == nil then fail(err) end
  return "opened " .. label
end

local function new_worktree(root, project, data)
  -- A branch name may hold slashes; a folder name may not.
  local dir = WORKTREES .. "/" .. project .. "/" .. (data.name:gsub("[/\\:]", "-"))
  local _, err
  if data.pr then
    -- gh knows how to fetch a fork's branch and set its upstream, so give it
    -- a detached worktree to check the pull request out in.
    _, err = pane.git(root, "worktree", "add", "--detach", dir)
    if err then fail(err) end
    local r = rex.exec({ "gh", "pr", "checkout", data.pr }, { cwd = dir, timeout = 60 })
    if r == nil or not r.ok then
      pane.git(root, "worktree", "remove", "--force", dir)
      fail("gh pr checkout " .. data.pr .. ": " .. pane.trim(r and r.stderr or "failed"))
    end
  elseif data.remote then
    _, err = pane.git(root, "worktree", "add", "--track", "-b", data.branch, dir, data.remote)
  else
    _, err = pane.git(root, "worktree", "add", dir, data.branch)
  end
  if err then fail(err) end
  return dir
end

local function switch_here(root, data)
  if not is_clean(root) then
    fail(pane.short(root) .. " has uncommitted changes; commit or stash them, or use a new worktree")
  end
  if data.pr then
    local r = rex.exec({ "gh", "pr", "checkout", data.pr }, { cwd = root, timeout = 60 })
    if r == nil or not r.ok then
      fail("gh pr checkout " .. data.pr .. ": " .. pane.trim(r and r.stderr or "failed"))
    end
  else
    -- git switch makes a tracking branch from a remote one by itself.
    local _, err = pane.git(root, "switch", data.branch)
    if err then fail(err) end
  end
  return "switched " .. pane.short(root) .. " to " .. data.name
end

local function run(ctx)
  if ctx.block_id == nil then fail("no focused pane") end
  local dir = pane.cwd(ctx.block_id)
  if dir == nil then fail("cannot tell the focused pane's directory") end
  local root = pane.repo_root(dir)
  if root == nil then fail(pane.short(dir) .. " is not in a Git repository") end

  local items, info = rows(root)
  local main = (worktrees(root) or {})[1]
  local project = pane.basename(main and main.path or root)
  if #items == 0 then return "nothing to open" end

  local id, why = rex.ui.pick({
    title = project,
    placeholder = "Worktree, pull request, or branch",
    items = items,
  })
  if id == nil then return why end
  local kind = unsep(id)
  local data = info[id]

  if kind == "wt" then return open_tab(ctx, project, data.path, data.name) end

  local how
  how, why = rex.ui.pick({
    title = data.name,
    placeholder = "Where to check it out",
    items = {
      { id = "new", title = "New worktree in a tab", subtitle = pane.short(WORKTREES .. "/" .. project), icon = "plus" },
      { id = "here", title = "Switch this checkout", subtitle = pane.short(root), icon = "branch" },
    },
  })
  if how == nil then return why end
  if how == "here" then return switch_here(root, data) end
  return open_tab(ctx, project, new_worktree(root, project, data), data.name)
end

rex.action({
  name = NAME,
  title = "Open Worktree…",
  description = "Open a worktree, or check out a pull request or branch in a new worktree or this checkout",
  category = "Git",
  keywords = "git worktree branch checkout switch pull request pr gh tab",
  run = run,
})

rex.bind("alt+cmd+w", NAME)
