-- GitHub panes for the focused pane's branch. Each key opens its pane beside
-- the focused one, and closes it when pressed again.
--
-- Toggle PR Checks   gh pr checks --watch for the branch's pull request
-- Toggle Issue       the branch's issue, in terminal-browser

local pane = require("collab.pane")

local function gh(dir, args)
  local argv = { "gh" }
  for _, a in ipairs(args) do argv[#argv + 1] = a end
  local r, err = rex.exec(argv, { cwd = dir, timeout = 15 })
  if r == nil then return nil, err end
  if not r.ok then return nil, pane.trim(r.stderr) end
  return r.stdout
end

local function json(dir, args)
  local out, err = gh(dir, args)
  if out == nil then return nil, err end
  return rex.json.decode(out)
end

---------------------------------------------------------------------------
-- Toggle PR Checks
---------------------------------------------------------------------------

local CHECKS = "checks:"

local function checks(ctx)
  local name = "pr_checks"
  if ctx.block_id and pane.toggle_off(ctx, CHECKS) then return "closed the checks pane" end
  local _, root = pane.context(name, ctx, true)

  local pr = json(root, { "pr", "view", "--json", "number" })
  if type(pr) ~= "table" or pr.number == nil then
    pane.fail(name, "the current branch has no pull request")
  end
  local ok, err = pane.split(ctx, {
    label = CHECKS .. "#" .. tostring(pr.number), cwd = root,
    command = { "gh", "pr", "checks", tostring(pr.number), "--watch" },
    direction = "vertical", side = "after", ratio = 0.7, keep_open = true,
  })
  if ok == nil then pane.fail(name, err) end
  return "watching checks of #" .. tostring(pr.number)
end

---------------------------------------------------------------------------
-- Toggle Issue
---------------------------------------------------------------------------

local ISSUE = "issue:"

-- branch_issue finds the issue a branch works on: from its name, as gh issue
-- develop writes it (6-some-title) or as issue-6 / gh-6, else from the
-- issues its pull request closes.
local function branch_issue(root)
  local branch = pane.trim(pane.git(root, "branch", "--show-current") or "")
  local number = branch:match("^(%d+)%-") or branch:match("^%a+/(%d+)%-")
    or branch:match("issue[-_/]?(%d+)") or branch:match("gh[-_](%d+)")
  if number then return number end
  local pr = json(root, { "pr", "view", "--json", "closingIssuesReferences" })
  local refs = type(pr) == "table" and pr.closingIssuesReferences or {}
  if refs[1] and refs[1].number then return tostring(refs[1].number) end
  return nil, branch
end

local function pick_issue(root, branch)
  local list = json(root, { "issue", "list", "--state", "open", "--limit", "100",
    "--json", "number,title,labels" })
  if type(list) ~= "table" or #list == 0 then return nil, "no open issue" end
  local items = {}
  for _, issue in ipairs(list) do
    local labels = {}
    for _, l in ipairs(issue.labels or {}) do labels[#labels + 1] = l.name end
    items[#items + 1] = {
      id = tostring(issue.number),
      title = "#" .. tostring(issue.number) .. " " .. issue.title,
      subtitle = table.concat(labels, ", "),
      icon = "tag",
    }
  end
  return rex.ui.pick({
    title = "Issue for " .. (branch ~= "" and branch or "this checkout"),
    placeholder = "No issue is linked to this branch; choose one",
    items = items,
  })
end

local function issue(ctx)
  local name = "toggle_issue"
  if ctx.block_id and pane.toggle_off(ctx, ISSUE) then return "closed the issue pane" end
  local _, root = pane.context(name, ctx, true)

  local number, branch = branch_issue(root)
  if number == nil then
    local why
    number, why = pick_issue(root, branch)
    if number == nil then
      if why == "cancelled" then return why end
      pane.fail(name, why)
    end
  end
  local found, err = json(root, { "issue", "view", number, "--json", "url" })
  if type(found) ~= "table" or found.url == nil then pane.fail(name, err or ("no issue #" .. number)) end

  local ok
  ok, err = pane.split(ctx, {
    label = ISSUE .. "#" .. number, cwd = root,
    command = { "terminal-browser", "open", found.url },
    direction = "horizontal", side = "after", ratio = 0.55,
  })
  if ok == nil then pane.fail(name, err) end
  return "opened issue #" .. number
end

rex.action({
  name = "pr_checks",
  title = "Toggle PR Checks",
  description = "Watch the CI checks of the current branch's pull request in a pane below; run again to close it",
  category = "Git",
  keywords = "github gh pull request ci checks status actions watch",
  run = checks,
})

rex.action({
  name = "toggle_issue",
  title = "Toggle Issue",
  description = "Show the current branch's GitHub issue in terminal-browser beside this pane; run again to close it",
  category = "Git",
  keywords = "github gh issue branch browser",
  run = issue,
})

rex.bind("alt+cmd+c", "pr_checks")
rex.bind("alt+cmd+i", "toggle_issue")
