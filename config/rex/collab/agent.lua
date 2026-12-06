-- Talk to the coding agent in this session without leaving the pane you are in.
--
-- Message Agent…            types a note into the agent and submits it.
-- Send Output to Agent…     sends the focused pane's last lines (a failing
--                           test, a stack trace) with an optional note.
--
-- With more than one agent in the session, Rex asks which one.

local pane = require("collab.pane")

local OUTPUT_LINES = 80
-- Keep the scrollback read small; only the tail is sent.
local OUTPUT_BYTES = 64 * 1024

-- pick_agent returns the agent pane to send to, other than from_block, or
-- nil and why.
local function pick_agent(ctx, from_block)
  local blocks, err = pane.blocks(ctx.session_id)
  if blocks == nil then return nil, err end
  local agents = {}
  for _, b in ipairs(blocks) do
    if b.block_id ~= from_block then
      local record = pane.agent(b.block_id)
      if record then
        b.app = record.effective_app or record.app
        b.state = record.state
        agents[#agents + 1] = b
      end
    end
  end
  if #agents == 0 then return nil, "no coding agent in this session" end
  if #agents == 1 then return agents[1] end

  local items, by_id = {}, {}
  for _, a in ipairs(agents) do
    by_id[a.block_id] = a
    local dir = pane.cwd(a.block_id)
    items[#items + 1] = {
      id = a.block_id,
      title = (a.window_label or "") .. " · " .. a.app,
      subtitle = (a.state or "") .. (dir and (" · " .. pane.short(dir)) or ""),
      icon = "terminal",
    }
  end
  local id, why = rex.ui.pick({ title = "Send to agent", placeholder = "Choose an agent", items = items })
  if id == nil then return nil, why end
  return by_id[id]
end

local function deliver(name, agent, text)
  local ok, err = pane.type_into(agent.block_id, text, true)
  if ok == nil then pane.fail(name, err) end
  return "sent to " .. agent.app
end

local function message(ctx)
  local name = "message_agent"
  local agent, why = pick_agent(ctx, nil)
  if agent == nil then
    if why ~= "cancelled" then pane.fail(name, why) end
    return why
  end
  local text
  text, why = rex.ui.input({
    title = "Message " .. agent.app,
    placeholder = "What should the agent do?",
    confirm = "Send",
  })
  if text == nil then return why end
  text = pane.trim(text)
  if text == "" then return "nothing to send" end
  return deliver(name, agent, text)
end

local function tail(block_id, count)
  local out = rex.block.call("com.superlogical.terminal", "format", {
    block_id = block_id, format = "text", trim = true, unwrap = true, max_bytes = OUTPUT_BYTES,
  })
  if out == nil or out.content == nil then return nil end
  local content, partial = out.content, false
  -- A long scrollback comes back cut at the start; read its end instead.
  if out.id and not out.eof and out.total then
    -- max_bytes counts the JSON-encoded reply, so one read may stop short
    -- of the end; keep reading until eof.
    local offset, parts = math.max(0, out.total - OUTPUT_BYTES), {}
    while offset < out.total do
      local part = rex.block.call("com.superlogical.terminal", "blob_read", {
        block_id = block_id, id = out.id, offset = offset, max_bytes = OUTPUT_BYTES,
      })
      if part == nil or part.data == nil or part.data == "" then break end
      parts[#parts + 1] = part.data
      offset = offset + #part.data
      if part.eof then break end
    end
    if #parts > 0 then content, partial = table.concat(parts), true end
  end
  local lines = {}
  for line in (content .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
  -- The read may start inside a line, or inside a character.
  if partial then table.remove(lines, 1) end
  while #lines > 0 and lines[#lines]:match("^%s*$") do lines[#lines] = nil end
  local first = math.max(1, #lines - count + 1)
  return table.concat(lines, "\n", first, #lines)
end

local function send_output(ctx, args)
  local name = "send_output_to_agent"
  if ctx.block_id == nil then pane.fail(name, "no focused pane") end
  local count = tonumber(args and args.lines) or OUTPUT_LINES

  local agent, why = pick_agent(ctx, ctx.block_id)
  if agent == nil then
    if why ~= "cancelled" then pane.fail(name, why) end
    return why
  end
  local output = tail(ctx.block_id, count)
  if output == nil or output == "" then pane.fail(name, "the focused pane has no output") end

  local note
  note, why = rex.ui.input({
    title = "Send the last " .. count .. " lines to " .. agent.app,
    placeholder = "Note (optional), e.g. fix this failure",
    confirm = "Send",
  })
  if note == nil then return why end
  note = pane.trim(note)

  local dir = pane.cwd(ctx.block_id)
  local where = dir and (" (in " .. pane.short(dir) .. ")") or ""
  local text = (note ~= "" and (note .. "\n\n") or "")
    .. "Output from my terminal" .. where .. ":\n```\n" .. output .. "\n```"
  return deliver(name, agent, text)
end

rex.action({
  name = "message_agent",
  title = "Message Agent…",
  description = "Type a note into the coding agent in this session and submit it",
  category = "Agents",
  keywords = "claude codex agent message prompt tell",
  run = message,
})

rex.action({
  name = "send_output_to_agent",
  title = "Send Output to Agent…",
  description = "Send the focused pane's last lines, with an optional note, to the coding agent in this session",
  category = "Agents",
  keywords = "claude codex agent output error test failure log",
  args = { lines = "integer?" },
  run = send_output,
})

rex.bind("alt+cmd+m", "message_agent")
rex.bind("alt+cmd+o", "send_output_to_agent")
