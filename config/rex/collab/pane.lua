-- Shared helpers: where a pane is, which repository it is in, and which
-- panes run a coding agent.

local M = {}

local TERMINAL = "com.superlogical.terminal"

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end
M.trim = trim

function M.fail(name, message)
  error(name .. ": " .. tostring(message), 0)
end

local home = os and os.getenv and os.getenv("HOME") or ""

-- short writes the home folder at the start of path as ~.
function M.short(path)
  if home ~= "" and path:sub(1, #home + 1) == home .. "/" then
    return "~" .. path:sub(#home + 1)
  end
  return path
end

function M.basename(path)
  return (path:gsub("/+$", ""):match("([^/]+)$")) or path
end

local function url_path(pwd)
  -- OSC 7 reports file://host/path with percent escapes.
  local path = pwd:match("^file://[^/]*(/.*)$")
  if path == nil then return pwd end
  path = path:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end)
  return path
end

-- cwd returns the directory of a terminal pane: the one its shell reported,
-- else the foreground program's, else the shell's.
function M.cwd(block_id)
  local reported = rex.block.call(TERMINAL, "pwd", { block_id = block_id })
  if reported and reported.pwd and reported.pwd ~= "" then
    return url_path(reported.pwd)
  end
  local proc = rex.block.call(TERMINAL, "process", { block_id = block_id })
  if proc then
    if proc.foreground and proc.foreground.cwd then return proc.foreground.cwd end
    for _, p in ipairs(proc.ancestors or {}) do
      if p.cwd then return p.cwd end
    end
  end
  return nil
end

-- git runs git in dir and returns its output, or nil and a message. It never
-- goes through a shell.
function M.git(dir, ...)
  local r, err = rex.exec({ "git", "-C", dir, ... })
  if r == nil then return nil, err end
  if not r.ok then
    local message = trim(r.stderr)
    return nil, message ~= "" and message or ("git exited with status " .. tostring(r.code))
  end
  return r.stdout
end

-- repo_root returns the top folder of the checkout that holds dir, or nil.
function M.repo_root(dir)
  local out = M.git(dir, "rev-parse", "--show-toplevel")
  if out == nil then return nil end
  return trim(out)
end

-- blocks lists every terminal block placed in the session's windows, with the
-- label of its window.
function M.blocks(session_id)
  local view, err = rex.session.view({ session_id = session_id })
  if view == nil then return nil, err end
  local list = {}
  for _, window in ipairs(view.windows or {}) do
    for _, layer in ipairs(window.layers or {}) do
      for _, block in ipairs(layer.blocks or {}) do
        if block.creator_name == TERMINAL then
          list[#list + 1] = {
            block_id = block.block_id,
            label = block.label,
            window_id = window.window_id,
            window_label = window.label,
          }
        end
      end
    end
  end
  return list, nil, view
end

-- agent returns the program-status record of the coding agent running in a
-- pane, such as { app = "claude-code", state = "working" }, or nil.
function M.agent(block_id)
  local status = rex.block.call(TERMINAL, "program_status", { block_id = block_id })
  if status == nil or type(status.records) ~= "table" then return nil end
  for _, record in ipairs(status.records) do
    if record.app or record.effective_app then return record end
  end
  return nil
end

-- type_into types text into a pane as one paste, so that newlines in it do
-- not submit early, and presses Return when submit is true.
function M.type_into(block_id, text, submit)
  local bracketed = false
  local modes = rex.block.call(TERMINAL, "modes", { block_id = block_id })
  for _, mode in ipairs(modes and modes.modes or {}) do
    if mode.name == "bracketed_paste" and mode.set then bracketed = true end
  end
  local data = bracketed and ("\27[200~" .. text .. "\27[201~") or text
  local ok, err = rex.block.call(TERMINAL, "write", { block_id = block_id, data = data })
  if ok == nil then return nil, err end
  if submit then
    -- A separate write, so the program sees Return as a key and not as
    -- part of the paste.
    return rex.block.call(TERMINAL, "write", { block_id = block_id, data = "\r" })
  end
  return ok
end

return M
