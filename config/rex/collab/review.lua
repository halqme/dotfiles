-- Toggle Review Layout: around the focused pane (usually the agent), open
-- lazygit on the left to read and stage the changes, and a shell below the
-- agent to run tests or fix things by hand. Run it again to close both.
--
--   +-------------+-----------+
--   |             |   agent   |
--   |   lazygit   +-----------+
--   |             |   shell   |
--   +-------------+-----------+

local pane = require("collab.pane")

local NAME = "review_layout"
local PREFIX = "review:"

-- review_blocks returns the review panes in the window that holds block_id.
local function review_blocks(session_id, block_id)
  local blocks = pane.blocks(session_id) or {}
  local window_id
  for _, b in ipairs(blocks) do
    if b.block_id == block_id then window_id = b.window_id end
  end
  local found = {}
  for _, b in ipairs(blocks) do
    if b.window_id == window_id and (b.label or ""):sub(1, #PREFIX) == PREFIX then
      found[#found + 1] = b
    end
  end
  return found
end

local function shell(cwd, label, command)
  return rex.layout.block({
    flavor = "com.superlogical.terminal.shell",
    label = PREFIX .. label,
    options = { cwd = cwd, command = command },
  })
end

local function run(ctx)
  if ctx.block_id == nil then pane.fail(NAME, "no focused pane") end

  local open = review_blocks(ctx.session_id, ctx.block_id)
  if #open > 0 then
    for _, b in ipairs(open) do
      rex.call("block.close", { session_id = ctx.session_id, block_id = b.block_id, undoable = true })
    end
    return "closed the review layout"
  end

  local dir = pane.cwd(ctx.block_id)
  if dir == nil then pane.fail(NAME, "cannot tell the focused pane's directory") end
  local root = pane.repo_root(dir)
  if root == nil then pane.fail(NAME, pane.short(dir) .. " is not in a Git repository") end

  local anchor = ctx.block_id
  local left, err = rex.session.new_split({
    session_id = ctx.session_id,
    anchor_id = anchor,
    direction = "horizontal",
    side = "before",
    ratio = 0.55,
    focus = true,
    layout = shell(root, "diff", { "lazygit" }),
  })
  if left == nil then pane.fail(NAME, err) end

  local below
  below, err = rex.session.new_split({
    session_id = ctx.session_id,
    anchor_id = anchor,
    direction = "vertical",
    side = "after",
    ratio = 0.65,
    layout = shell(dir, "shell"),
  })
  if below == nil then pane.fail(NAME, err) end
  return "opened the review layout in " .. pane.short(root)
end

rex.action({
  name = NAME,
  title = "Toggle Review Layout",
  description = "Open lazygit and a shell around the focused agent pane to review and fix its changes; run again to close them",
  category = "Git",
  keywords = "review diff lazygit agent layout fix",
  run = run,
})

rex.bind("alt+cmd+r", NAME)
