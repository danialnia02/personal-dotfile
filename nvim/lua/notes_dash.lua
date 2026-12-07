-- Notes-focused nvdash (the page shown when opening nvim): greeting, today's
-- tasks from inbox/tasks.md ("## Today" section, same rule as yasb/todo-summary.ps1),
-- recently edited notes, and shortcuts. Colours are set in chadrc.lua (hl_override).
local notes = "C:/Users/daani/Documents/notes"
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

local function header()
  local h = tonumber(os.date "%H")
  local part = h < 12 and "morning" or h < 18 and "afternoon" or "evening"
  return {
    "███╗   ██╗ ██████╗ ████████╗███████╗███████╗",
    "████╗  ██║██╔═══██╗╚══██╔══╝██╔════╝██╔════╝",
    "██╔██╗ ██║██║   ██║   ██║   █████╗  ███████╗",
    "██║╚██╗██║██║   ██║   ██║   ██╔══╝  ╚════██║",
    "██║ ╚████║╚██████╔╝   ██║   ███████╗███████║",
    "╚═╝  ╚═══╝ ╚═════╝    ╚═╝   ╚══════╝╚══════╝",
    "",
    "good " .. part .. ", daani",
    os.date "%A, %d %B %Y",
    "",
  }
end

local function text(txt, hl) return { txt = txt, hl = hl or "NvDashFooter", no_gap = true } end
local gap = { txt = "", no_gap = true }

-- cd into the vault first so obsidian.nvim and telescope work from the right place
local function btn(label, key, cmd)
  return { txt = label, keys = key, cmd = "cd " .. notes .. " | " .. cmd, no_gap = true }
end

local function buttons()
  local list = { text("Today", "NvDashAscii") }
  local today, elsewhere = today_tasks()
  if #today == 0 then list[#list + 1] = text "  nothing planned" end
  for i, task in ipairs(today) do
    if i > MAX_TASKS then
      list[#list + 1] = text("  … +" .. (#today - MAX_TASKS) .. " more")
      break
    end
    if vim.fn.strdisplaywidth(task) > MAX_W then task = vim.fn.strcharpart(task, 0, MAX_W - 1) .. "…" end
    list[#list + 1] = text("  ○ " .. task)
  end
  if elsewhere > 0 then list[#list + 1] = text("  " .. elsewhere .. " more in tasks") end

  local recent = recent_notes()
  if #recent > 0 then
    list[#list + 1] = gap
    list[#list + 1] = text("Recent notes", "NvDashAscii")
    for i, n in ipairs(recent) do
      local label = n.name:gsub("%.md$", ""):gsub("^.*/", "")
      if vim.fn.strdisplaywidth(label) > MAX_W then label = vim.fn.strcharpart(label, 0, MAX_W - 1) .. "…" end
      list[#list + 1] = {
        txt = "  󰈙 " .. label,
        keys = tostring(i),
        cmd = "cd " .. notes .. " | e " .. vim.fn.fnameescape(notes .. "/" .. n.name),
        no_gap = true,
      }
    end
  end

  vim.list_extend(list, {
    gap,
    btn("󰝒  New note", "n", [[lua require("lazy").load { plugins = { "obsidian.nvim" } }; vim.cmd "ObsidianNew"]]),
    btn("󰄲  Tasks", "t", "e inbox/tasks.md"),
    btn("󰈞  Find note", "f", "Telescope find_files"),
    btn("󰈭  Search notes", "s", "Telescope live_grep"),
    gap,
    { txt = "󰁯  Restore session", keys = "l", cmd = "AutoSession restore", no_gap = true },
    { txt = "󰆓  Sessions", keys = "w", cmd = "AutoSession search", no_gap = true },
    { txt = "󰈚  Recent files", keys = "r", cmd = "Telescope oldfiles", no_gap = true },
    { txt = "  Dotfiles", keys = "d", cmd = "cd C:/Users/daani/dotfiles | Telescope find_files", no_gap = true },
    { txt = "󰒲  Plugins", keys = "p", cmd = "Lazy", no_gap = true },
    { txt = "󰗼  Quit", keys = "q", cmd = "qa", no_gap = true },
    gap,
  })

  local v = vim.version()
  local ok, stats = pcall(function() return require("lazy").stats() end)
  local plugins = ok and (" · " .. stats.count .. " plugins") or ""
  list[#list + 1] = text(("nvim %d.%d.%d%s"):format(v.major, v.minor, v.patch, plugins))
  return list
end

return {
  load_on_startup = true,
  header = header,
  buttons = buttons,
}
