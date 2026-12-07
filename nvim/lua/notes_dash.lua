-- Start page (nvdash): the fastfetch eagle, greeting, today's tasks from
-- inbox/tasks.md ("## Today" section, same rule as yasb/todo-summary.ps1),
-- recently edited notes and shortcuts. Colours are set in chadrc.lua (hl_override).
-- Sections are dropped lowest-priority-first when the window is too short for the eagle.
local notes = "C:/Users/daani/Documents/notes"
local eagle_file = vim.fn.fnamemodify(vim.fn.resolve(vim.fn.stdpath "config"), ":h") .. "/fastfetch/eagle-logo.txt"
local MAX_TASKS, MAX_W, MAX_RECENT = 6, 46, 5

local function today_tasks()
  local f = io.open(notes .. "/inbox/tasks.md")
  if not f then return {}, 0 end
  local today, elsewhere, in_today = {}, 0, false
  for line in f:lines() do
    local t = vim.trim(line)
    if t:match "^#+%s+Today%s*$" then
      in_today = true
    else
      if in_today and (t:match "^#+%s" or t:match "^%-%-%-+$") then in_today = false end
      local task = line:match "^%s*[-*]%s*%[ %]%s*(.+)$"
      if task then
        if in_today then today[#today + 1] = vim.trim(task) else elsewhere = elsewhere + 1 end
      end
    end
  end
  f:close()
  return today, elsewhere
end

-- newest-edited .md files in the vault (skips attachments, templates, sync conflicts)
local function recent_notes()
  local found = {}
  for name, kind in vim.fs.dir(notes, { depth = 4, skip = function(d) return not d:match "^assets" and not d:match "^templates" end }) do
    if kind == "file" and name:match "%.md$" and not name:match "sync%-conflict" then
      local st = vim.uv.fs_stat(notes .. "/" .. name)
      if st then found[#found + 1] = { name = name, mtime = st.mtime.sec } end
    end
  end
  table.sort(found, function(a, b) return a.mtime > b.mtime end)
  return vim.list_slice(found, 1, MAX_RECENT)
end

-- the eagle, minus fastfetch's "$1".."$6" colour markers, padded to one width so
-- nvdash (which centres each line on its own) keeps the shape
local function eagle()
  local f = io.open(eagle_file)
  if not f then return {} end
  local lines, w = {}, 0
  for line in f:lines() do
    line = line:gsub("\r", ""):gsub("^%$%d", "")
    lines[#lines + 1] = line
    w = math.max(w, vim.fn.strdisplaywidth(line))
  end
  f:close()
  for i, line in ipairs(lines) do
    lines[i] = line .. string.rep(" ", w - vim.fn.strdisplaywidth(line))
  end
  return lines
end

local function header()
  local h = tonumber(os.date "%H")
  local part = h < 12 and "morning" or h < 18 and "afternoon" or "evening"
  local lines = eagle()
  vim.list_extend(lines, { "", "good " .. part .. ", daani", os.date "%A, %d %B %Y", "" })
  return lines
end

local function text(txt, hl) return { txt = txt, hl = hl or "NvDashFooter", no_gap = true } end
local gap = { txt = "", no_gap = true }

-- cd into the vault first so obsidian.nvim and telescope work from the right place
local function btn(label, key, cmd)
  return { txt = label, keys = key, cmd = "cd " .. notes .. " | " .. cmd, no_gap = true }
end

local function key(label, k, cmd) return { txt = label, keys = k, cmd = cmd, no_gap = true } end

local function buttons()
  local today, elsewhere = today_tasks()
  local today_sec = { text("Today", "NvDashAscii") }
  if #today == 0 then today_sec[#today_sec + 1] = text "  nothing planned" end
  for i, task in ipairs(today) do
    if i > MAX_TASKS then
      today_sec[#today_sec + 1] = text("  … +" .. (#today - MAX_TASKS) .. " more")
      break
    end
    if vim.fn.strdisplaywidth(task) > MAX_W then task = vim.fn.strcharpart(task, 0, MAX_W - 1) .. "…" end
    today_sec[#today_sec + 1] = text("  ○ " .. task)
  end
  if elsewhere > 0 then today_sec[#today_sec + 1] = text("  " .. elsewhere .. " more in tasks") end

  local recent_sec = {}
  local recent = recent_notes()
  if #recent > 0 then
    recent_sec = { gap, text("Recent notes", "NvDashAscii") }
    for i, n in ipairs(recent) do
      local label = n.name:gsub("%.md$", ""):gsub("^.*/", "")
      if vim.fn.strdisplaywidth(label) > MAX_W then label = vim.fn.strcharpart(label, 0, MAX_W - 1) .. "…" end
      recent_sec[#recent_sec + 1] = key(
        "  󰈙 " .. label,
        tostring(i),
        "cd " .. notes .. " | e " .. vim.fn.fnameescape(notes .. "/" .. n.name)
      )
    end
  end

  local v = vim.version()
  local ok, stats = pcall(function() return require("lazy").stats() end)

  -- display order; higher prio = dropped last (nil prio = always kept)
  local sections = {
    { prio = 5, rows = today_sec },
    { prio = 2, rows = recent_sec },
    {
      prio = 4,
      rows = {
        gap,
        btn("󰝒  New note", "n", [[lua require("lazy").load { plugins = { "obsidian.nvim" } }; vim.cmd "ObsidianNew"]]),
        btn("󰄲  Tasks", "t", "e inbox/tasks.md"),
        btn("󰈞  Find note", "f", "Telescope find_files"),
        btn("󰈭  Search notes", "s", "Telescope live_grep"),
      },
    },
    {
      prio = 3,
      rows = {
        gap,
        key("󰁯  Restore session", "l", "AutoSession restore"),
        key("󰆓  Sessions", "w", "AutoSession search"),
        key("󰈚  Recent files", "r", "Telescope oldfiles"),
        key("  Dotfiles", "d", "cd C:/Users/daani/dotfiles | Telescope find_files"),
        key("󰒲  Plugins", "p", "Lazy"),
      },
    },
    { prio = 5, rows = { gap, key("󰗼  Quit", "q", "qa") } },
    {
      prio = 1,
      rows = {
        gap,
        text(("nvim %d.%d.%d%s"):format(v.major, v.minor, v.patch, ok and (" · " .. stats.count .. " plugins") or "")),
      },
    },
  }

  -- nvdash adds 3 rows of its own; the statusline/cmdline take 2
  local budget = vim.o.lines - 2 - 3 - #header()
  local function total()
    local n = 0
    for _, s in ipairs(sections) do n = n + #s.rows end
    return n
  end
  while total() > budget do
    local worst
    for i, s in ipairs(sections) do
      if #s.rows > 0 and s.prio < 5 and (not worst or s.prio < sections[worst].prio) then worst = i end
    end
    if not worst then break end
    sections[worst].rows = {}
  end

  local list = {}
  for _, s in ipairs(sections) do vim.list_extend(list, s.rows) end
  return list
end

return {
  load_on_startup = true,
  header = header,
  buttons = buttons,
}
