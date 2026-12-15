local options = {
  formatters_by_ft = {
    lua = { "stylua" },
    sql = { "sqlfluff" },
    php = { "prettier_php" },
    xml = { "xmlformat" },
    c = { "clang-format" },
    cpp = { "clang-format" },
    java = { "google-java-format" },
    json = { "prettier" },
    -- css = { "prettier" },
    -- html = { "prettier" },
  },

  formatters = {
    -- no PHP runtime on this machine, so use prettier's PHP plugin (npm i -g @prettier/plugin-php)
    prettier_php = {
      command = "prettier",
      args = {
        "--plugin=" .. vim.fn.expand "~/AppData/Roaming/npm/node_modules/@prettier/plugin-php/src/index.mjs",
        "--parser=php",
        "--stdin-filepath",
        "$FILENAME",
      },
    },
    sqlfluff = {
      -- pip --user puts the exe outside PATH on this machine
      command = vim.fn.executable "sqlfluff" == 1 and "sqlfluff"
        or vim.fn.expand "~/AppData/Roaming/Python/Python312/Scripts/sqlfluff.exe",
      -- dialect: mysql by default; `:let g:sql_dialect = "tsql"` for MSSQL
      args = function()
        return { "format", "--dialect", vim.g.sql_dialect or "mysql", "-" }
      end,
      stdin = true,
      require_cwd = false,
    },
  },

  -- format_on_save = {
  --   -- These options will be passed to conform.format()
  --   timeout_ms = 500,
  --   lsp_fallback = true,
  -- },
}

return options
