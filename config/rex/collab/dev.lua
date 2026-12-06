-- Toggle Dev Server   run the project's dev command in a pane below; pressed
--                     again, stop it and close the pane
-- Toggle Browser      pick a port that a pane in this session listens on
--                     and open it in terminal-browser beside this pane;
--                     pressed again, close the browser

local pane = require("collab.pane")

local TERMINAL = "com.superlogical.terminal"

local function exists(path)
  local f = io.open(path, "r")
  if f == nil then return false end
  f:close()
  return true
end

local function read(path)
  local f = io.open(path, "r")
  if f == nil then return nil end
  local text = f:read("*a")
  f:close()
  return text
end

---------------------------------------------------------------------------
-- Toggle Dev Server
---------------------------------------------------------------------------

local DEV = "dev:"

local function has_mise_task(dir, task)
  local r = rex.exec({ "mise", "tasks", "ls", "--json" }, { cwd = dir, timeout = 10 })
  if r == nil or not r.ok then return false end
  local tasks = rex.json.decode(r.stdout)
  for _, t in ipairs(type(tasks) == "table" and tasks or {}) do
    if t.name == task then return true end
  end
  return false
end

local function package_runner(dir)
  if exists(dir .. "/bun.lock") or exists(dir .. "/bun.lockb") then return { "bun", "run", "dev" } end
  if exists(dir .. "/pnpm-lock.yaml") then return { "pnpm", "dev" } end
  if exists(dir .. "/yarn.lock") then return { "yarn", "dev" } end
  return { "npm", "run", "dev" }
end

-- dev_command finds the command that starts dir's dev server, in the order a
-- person would reach for it: a mise task, a package.json script, a make
-- target.
local function dev_command(dir)
  if has_mise_task(dir, "dev") then return { "mise", "run", "dev" } end
  local package = read(dir .. "/package.json")
  if package then
    local ok, data = pcall(rex.json.decode, package)
    if ok and type(data) == "table" and type(data.scripts) == "table" and data.scripts.dev then
      return package_runner(dir)
    end
  end
  local makefile = read(dir .. "/Makefile")
  if makefile and ("\n" .. makefile):find("\ndev:") then return { "make", "dev" } end
  return nil
end

local function split_words(text)
  local words = {}
  for w in text:gmatch("%S+") do words[#words + 1] = w end
  return words
end

local function dev(ctx)
  local name = "dev_server"
  if ctx.block_id and pane.toggle_off(ctx, DEV) then return "stopped the dev server" end
  local dir, root = pane.context(name, ctx, false)

  -- The focused folder first, so a package inside a monorepo runs its own.
  local where, command = dir, dev_command(dir)
  if command == nil and root and root ~= dir then where, command = root, dev_command(root) end
  if command == nil then
    local typed, why = rex.ui.input({
      title = "Dev server in " .. pane.short(dir),
      placeholder = "No dev command found; type one, e.g. python -m http.server",
      confirm = "Run",
    })
    if typed == nil then return why end
    command = split_words(typed)
    if #command == 0 then return "nothing to run" end
    where = dir
  end

  local ok, err = pane.split(ctx, {
    label = DEV .. command[#command], cwd = where, command = command,
    direction = "vertical", side = "after", ratio = 0.7, keep_open = true,
  })
  if ok == nil then pane.fail(name, err) end
  return "started " .. table.concat(command, " ") .. " in " .. pane.short(where)
end

---------------------------------------------------------------------------
-- Toggle Browser
---------------------------------------------------------------------------

local BROWSER = "browser:"

-- listening lists the ports that programs in the session's panes listen on,
-- one row for each port.
local function listening(session_id)
  local rows, seen = {}, {}
  for _, b in ipairs(pane.blocks(session_id) or {}) do
    local res = rex.block.call(TERMINAL, "ports", { block_id = b.block_id })
    local names = {}
    for _, p in ipairs(res and res.processes or {}) do
      names[p.pid] = p.script and pane.basename(p.script) or p.name
    end
    for _, p in ipairs(res and res.ports or {}) do
      if p.protocol == "tcp" and not seen[p.port] then
        seen[p.port] = true
        rows[#rows + 1] = {
          id = tostring(p.port),
          title = "localhost:" .. tostring(p.port),
          subtitle = (names[p.pid] or "?") .. " · " .. (b.window_label or "") .. " / " .. (b.label or ""),
          icon = "globe",
        }
      end
    end
  end
  table.sort(rows, function(a, b) return tonumber(a.id) < tonumber(b.id) end)
  return rows
end

local function browser(ctx)
  local name = "toggle_browser"
  if ctx.block_id and pane.toggle_off(ctx, BROWSER) then return "closed the browser" end
  if ctx.block_id == nil then pane.fail(name, "no focused pane") end

  local items = listening(ctx.session_id)
  local port, why
  if #items == 1 then
    port = items[1].id
  else
    port, why = rex.ui.pick({
      title = "Open in browser",
      placeholder = #items == 0 and "Nothing is listening; type a port or URL" or "Choose a port, or type a URL",
      allow_other = true,
      items = items,
    })
    if port == nil then return why end
    if type(port) == "table" then port = pane.trim(port.text or "") end
    if port == "" then return "nothing to open" end
  end
  local url = port:match("^%d+$") and ("localhost:" .. port) or port

  local ok, err = pane.split(ctx, {
    label = BROWSER .. url, command = { "terminal-browser", "open", url },
    direction = "horizontal", side = "after", ratio = 0.5,
  })
  if ok == nil then pane.fail(name, err) end
  return "opened " .. url
end

rex.action({
  name = "dev_server",
  title = "Toggle Dev Server",
  description = "Run the project's dev command in a pane below; run again to stop it",
  category = "Dev",
  keywords = "dev server run start stop npm pnpm bun mise make",
  run = dev,
})

rex.action({
  name = "toggle_browser",
  title = "Toggle Browser",
  description = "Open a port this session listens on, or a URL, in terminal-browser beside this pane; run again to close it",
  category = "Dev",
  keywords = "browser port localhost preview open url terminal-browser",
  run = browser,
})

rex.bind("alt+cmd+d", "dev_server")
rex.bind("alt+cmd+b", "toggle_browser")
