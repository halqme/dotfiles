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

local function run(ctx)
  if ctx.block_id and pane.toggle_off(ctx, PREFIX) then return "closed the review layout" end
  local dir, root = pane.context(NAME, ctx, true)

  local ok, err = pane.split(ctx, {
    label = PREFIX .. "diff", cwd = root, command = { "lazygit" },
    direction = "horizontal", side = "before", ratio = 0.55, focus = true,
  })
  if ok == nil then pane.fail(NAME, err) end
  ok, err = pane.split(ctx, {
    label = PREFIX .. "shell", cwd = dir,
    direction = "vertical", side = "after", ratio = 0.65,
  })
  if ok == nil then pane.fail(NAME, err) end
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
