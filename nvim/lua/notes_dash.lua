-- Start page (nvdash): the fastfetch eagle, greeting, then two columns. Left: today's tasks from
-- inbox/tasks.md ("## Today" section, same rule as yasb/todo-summary.ps1), recent and random
-- notes, note shortcuts. Right: headlines, system shortcuts. h/l switch column, j/k move.
-- Colours are set in chadrc.lua (hl_override). Sections drop lowest-priority-first on short windows.
local notes = "C:/Users/daani/Documents/notes"
local eagle_file = vim.fn.fnamemodify(vim.fn.resolve(vim.fn.stdpath "config"), ":h") .. "/fastfetch/eagle-logo.txt"
local MAX_TASKS, MAX_RECENT = 6, 5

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

-- Startup never scans the vault or touches the network: the note list and the headlines are
-- read from small cache files. The vault list is rebuilt when nvim exits; the headlines are
-- refreshed in the background shortly after startup (at most once an hour).
local cache_dir = vim.fn.stdpath "cache" .. "/notes_dash"
local NEWS_TTL = 3600

local function read_json(name)
  local f = io.open(cache_dir .. "/" .. name)
  if not f then return nil end
  local ok, data = pcall(vim.json.decode, f:read "*a")
  f:close()
  return ok and data or nil
end

local function write_json(name, data)
  vim.fn.mkdir(cache_dir, "p")
  local f = io.open(cache_dir .. "/" .. name, "w")
  if f then
    f:write(vim.json.encode(data))
    f:close()
  end
end

-- every .md in the vault except attachments, templates, hidden folders, sync conflicts and
-- anything password-ish (these names end up on the start page)
local function scan_vault()
  local found = {}
  local skip = function(d) return not (d:match "^assets" or d:match "^templates" or d:match "^%.") end
  for name, kind in vim.fs.dir(notes, { depth = 4, skip = skip }) do
    if kind == "file" and name:match "%.md$" and not name:lower():match "sync%-conflict" and not name:lower():match "password" then
      local st = vim.uv.fs_stat(notes .. "/" .. name)
      if st then found[#found + 1] = { name = name, mtime = st.mtime.sec } end
    end
  end
  return found
end

local function vault_files()
  local cached = read_json "vault.json"
  if cached and cached.files then return cached.files end
  local files = scan_vault()
  write_json("vault.json", { files = files })
  return files
end

-- newest-edited notes. The cached list can be a session old, so re-stat the top candidates:
-- that drops deleted files and picks up edits made since the last scan.
local function recent_notes(files)
  table.sort(files, function(a, b) return a.mtime > b.mtime end)
  local out = {}
  for _, f in ipairs(vim.list_slice(files, 1, MAX_RECENT + 5)) do
    local st = vim.uv.fs_stat(notes .. "/" .. f.name)
    if st then out[#out + 1] = { name = f.name, mtime = st.mtime.sec } end
  end
  table.sort(out, function(a, b) return a.mtime > b.mtime end)
  return vim.list_slice(out, 1, MAX_RECENT)
end

local function random_note(files)
  if #files == 0 then return end
  math.randomseed(os.time())
  for _ = 1, 10 do
    local f = files[math.random(#files)]
    if f and not f.name:match "^inbox/tasks" and not f.name:match "^inbox/completed" and vim.uv.fs_stat(notes .. "/" .. f.name) then
      return f
    end
  end
end

-- headlines ------------------------------------------------------------------------------
local function html_decode(s)
  s = s:gsub("<!%[CDATA%[(.-)%]%]>", "%1"):gsub("&#(%d+);", function(n) return vim.fn.nr2char(tonumber(n)) end)
  s = s:gsub("&amp;", "&"):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", '"'):gsub("&apos;", "'")
  return vim.trim((s:gsub("\194\160", " ")))
end

-- source name -> { url, parse(body) -> { {title, url}, ... } }. Only sources that allow
-- automated fetching: BleepingComputer's feed answers scripts with a 403.
local function rss(n)
  return function(body)
    local items = {}
    for item in body:gmatch "<item[ >].-</item>" do
      local title, link = item:match "<title>(.-)</title>", item:match "<link>(.-)</link>"
      if title and link then items[#items + 1] = { title = html_decode(title), url = html_decode(link) } end
      if #items == n then break end
    end
    return items
  end
end

local NEWS = {
  ST = { url = "https://www.straitstimes.com/news/singapore/rss.xml", parse = rss(5) },
  THN = { url = "https://feeds.feedburner.com/TheHackersNews", parse = rss(3) },
  HN = {
    url = "https://hn.algolia.com/api/v1/search?tags=front_page&hitsPerPage=2",
    parse = function(body)
      local items = {}
      for _, h in ipairs(vim.json.decode(body).hits or {}) do
        items[#items + 1] = { title = h.title, url = h.url or ("https://news.ycombinator.com/item?id=" .. h.objectID) }
      end
      return items
    end,
  },
}
local NEWS_ORDER = { "ST", "THN", "HN" } -- Singapore first, then security/IT
local NEWS_KEYS = { "6", "7", "8", "9", "0", "a", "b", "c", "e", "g" }

local function refresh_news()
  local cache = read_json "news.json" or {}
  if os.time() - (cache.ts or 0) < NEWS_TTL then return end
  for src, def in pairs(NEWS) do
    vim.system({ "curl", "-s", "-L", "-m", "10", def.url }, { text = true }, function(res)
      vim.schedule(function()
        if res.code ~= 0 then return end
        local ok, items = pcall(def.parse, res.stdout)
        if not ok or #items == 0 then return end
        local latest = read_json "news.json" or {}
        latest[src] = items
        latest.ts = os.time()
        write_json("news.json", latest)
      end)
    end)
  end
end

local function headlines()
  local cache = read_json "news.json" or {}
  local out = {}
  for _, src in ipairs(NEWS_ORDER) do
    for _, item in ipairs(cache[src] or {}) do
      out[#out + 1] = { src = src, title = item.title, url = item.url }
    end
  end
  return out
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


-- Two columns: notes on the left, headlines + system on the right. Sections are lists of plain
-- cells; render() turns a cell into a fixed-width nvdash "multicolumn" cell and two cells are
-- zipped into one row.
local W -- column width, set in buttons()
local reg = {} -- trimmed cell text -> { cmd, side }, read by the h/j/k/l/<cr> handlers below

local strw = vim.api.nvim_strwidth
local function text(txt, hl) return { txt = txt, hl = hl or "NvDashFooter" } end
local gap = { txt = "" }
local function key(label, k, cmd) return { txt = label, keys = k, cmd = cmd } end
-- cd into the vault first so obsidian.nvim and telescope work from the right place
local function btn(label, k, cmd) return key(label, k, "cd " .. notes .. " | " .. cmd) end

local function render(c, side)
  local txt = c and c.txt or ""
  local lim, kw = W - 2, c and c.keys and #c.keys + 1 or 0
  if strw(txt) > lim - kw then txt = vim.fn.strcharpart(txt, 0, lim - kw - 1) .. "…" end
  if kw > 0 then txt = txt .. string.rep(" ", lim - kw - strw(txt)) .. " " .. c.keys end
  txt = txt .. string.rep(" ", W - strw(txt))
  if kw == 0 then return { txt = txt, hl = c and c.hl, pad = 0 } end
  reg[vim.trim(txt)] = { cmd = c.cmd, side = side }
  return { txt = txt, hl = "NvDashButtons", keys = c.keys, cmd = c.cmd, pad = 0 }
end

local function column(secs)
  local list = {}
  for _, s in ipairs(secs) do vim.list_extend(list, s.rows) end
  while list[1] == gap do table.remove(list, 1) end
  return list
end

local function height(secs)
  local n = 0
  for _, s in ipairs(secs) do n = n + #s.rows end
  return n
end

local function buttons()
  W = math.max(30, math.min(50, math.floor((vim.o.columns - 14) / 2)))
  reg = {}

  local today, elsewhere = today_tasks()
  local today_sec = { text("Today", "NvDashAscii") }
  if #today == 0 then today_sec[#today_sec + 1] = text "  nothing planned" end
  for i, task in ipairs(today) do
    if i > MAX_TASKS then
      today_sec[#today_sec + 1] = text("  … +" .. (#today - MAX_TASKS) .. " more")
      break
    end
    today_sec[#today_sec + 1] = text("  ○ " .. task)
  end
  if elsewhere > 0 then today_sec[#today_sec + 1] = text("  " .. elsewhere .. " more in tasks") end

  local files = vault_files()
  local recent_sec = {}
  local recent = recent_notes(files)
  if #recent > 0 then
    recent_sec = { gap, text("Recent notes", "NvDashAscii") }
    for i, n in ipairs(recent) do
      local label = n.name:gsub("%.md$", ""):gsub("^.*/", "")
      recent_sec[#recent_sec + 1] = key("  󰈙 " .. label, tostring(i), "cd " .. notes .. " | e " .. vim.fn.fnameescape(notes .. "/" .. n.name))
    end
  end

  local revisit_sec = {}
  local pick = random_note(files)
  if pick then
    local label = pick.name:gsub("%.md$", ""):gsub("^.*/", "")
    revisit_sec = {
      gap,
      text("Revisit", "NvDashAscii"),
      key("  󰑐 " .. label, "v", "cd " .. notes .. " | e " .. vim.fn.fnameescape(notes .. "/" .. pick.name)),
    }
  end

  local news_sec = { text("Headlines", "NvDashAscii") }
  local news = headlines()
  if #news == 0 then news_sec[#news_sec + 1] = text "  fetching… shows on next start" end
  for i, n in ipairs(vim.list_slice(news, 1, #NEWS_KEYS)) do
    news_sec[#news_sec + 1] = key("  󰎕 " .. n.src .. "  " .. n.title, NEWS_KEYS[i], ("lua vim.ui.open(%q)"):format(n.url))
  end

  local v = vim.version()
  local ok, stats = pcall(function() return require("lazy").stats() end)

  -- display order; higher prio = dropped last (prio 5 is never dropped)
  local left = {
    { prio = 5, rows = today_sec },
    { prio = 2.5, rows = recent_sec },
    { prio = 1.5, rows = revisit_sec },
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
  }
  local right = {
    { prio = 2, rows = news_sec },
    {
      prio = 3,
      rows = {
        gap,
        key("󰁯  Restore session", "R", "AutoSession restore"),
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

  -- nvdash adds 3 rows of its own; the statusline/cmdline take 2. Drop the lowest-priority
  -- section of the taller column until the taller column fits under the eagle.
  local budget = vim.o.lines - 2 - 3 - #header()
  while math.max(height(left), height(right)) > budget do
    local col = height(left) >= height(right) and left or right
    local worst
    for _, s in ipairs(col) do
      if #s.rows > 0 and s.prio < 5 and (not worst or s.prio < worst.prio) then worst = s end
    end
    if not worst then break end
    worst.rows = {}
  end

  local L, R, rows = column(left), column(right), {}
  for i = 1, math.max(#L, #R) do
    rows[i] = { multicolumn = true, no_gap = true, render(L[i], 1), render(R[i], 2) }
  end
  return rows
end

-- nvdash's own j/k/<cr> assume one button per row and use row numbers saved when the page
-- opened (stale after a resize); off a button they throw E5108 "Expected 2 arguments".
-- Replace them with versions that read the cells from the buffer's extmarks every time.
-- nvdash never clears its old marks when it redraws on resize, so keep only the newest
-- (highest id) mark per label. The current column is remembered in b:dash_side.
local function cells(buf)
  local newest = {}
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, vim.api.nvim_create_namespace "nvdash", 0, -1, { details = true })) do
    local x = m[4].virt_text_win_col or 0
    for _, ch in ipairs(m[4].virt_text or {}) do
      local label = vim.trim(ch[1])
      if reg[label] and (ch[2] or ""):lower() == "nvdashbuttons" and (not newest[label] or m[1] > newest[label].id) then
        newest[label] = { id = m[1], row = m[2] + 1, col = x, side = reg[label].side, cmd = reg[label].cmd }
      end
      x = x + strw(ch[1])
    end
  end
  local list = vim.tbl_values(newest)
  table.sort(list, function(a, b) return a.row < b.row end)
  return list
end

local function side_of(buf) return vim.b[buf].dash_side or 1 end

-- dir 0: nearest row in `side` (h/l); dir +-1: next/previous cell in `side`, wrapping (j/k)
local function jump(buf, side, dir)
  local cur = vim.api.nvim_win_get_cursor(0)[1]
  local list = vim.tbl_filter(function(c) return c.side == side end, cells(buf))
  local target
  if dir == 0 then
    for _, c in ipairs(list) do
      if not target or math.abs(c.row - cur) < math.abs(target.row - cur) then target = c end
    end
  else
    for i = dir > 0 and 1 or #list, dir > 0 and #list or 1, dir do
      if (list[i].row - cur) * dir > 0 then
        target = list[i]
        break
      end
    end
    target = target or (dir > 0 and list[1] or list[#list])
  end
  if not target then return end
  vim.b[buf].dash_side = side
  vim.api.nvim_win_set_cursor(0, { target.row, target.col })
end

local function activate(buf)
  local cur, side, found = vim.api.nvim_win_get_cursor(0)[1], side_of(buf), nil
  for _, c in ipairs(cells(buf)) do
    if c.row == cur and (not found or c.side == side) then found = c end
  end
  if found then vim.cmd(found.cmd) end
end

-- rebuild the vault cache on exit (not at startup); refresh headlines once the UI is up
vim.api.nvim_create_autocmd("VimLeavePre", {
  callback = function() pcall(write_json, "vault.json", { files = scan_vault() }) end,
})
vim.defer_fn(function() pcall(refresh_news) end, 1000)

vim.api.nvim_create_autocmd("FileType", {
  pattern = "nvdash",
  callback = function(ev)
    local b = ev.buf
    local o = { buffer = b }
    for _, k in ipairs { "j", "<down>" } do vim.keymap.set("n", k, function() jump(b, side_of(b), 1) end, o) end
    for _, k in ipairs { "k", "<up>" } do vim.keymap.set("n", k, function() jump(b, side_of(b), -1) end, o) end
    for _, k in ipairs { "h", "<left>" } do vim.keymap.set("n", k, function() jump(b, 1, 0) end, o) end
    for _, k in ipairs { "l", "<right>" } do vim.keymap.set("n", k, function() jump(b, 2, 0) end, o) end
    vim.keymap.set("n", "<cr>", function() activate(b) end, o)
    vim.b[b].dash_side = 1
    if vim.api.nvim_get_current_buf() == b then pcall(jump, b, 1, 0) end -- start on the first note
  end,
})

return {
  load_on_startup = true,
  header = header,
  buttons = buttons,
}
