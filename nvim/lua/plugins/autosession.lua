return {
  "rmagatti/auto-session",
  lazy = false,
  dependencies = {
    "nvim-telescope/telescope.nvim",
  },
  keys = {
    { "<leader>ww", "<cmd>AutoSession search<CR>", desc = "Session search" },
    { "<leader>ws", "<cmd>AutoSession save<CR>", desc = "Session [s]ave" },
    { "<leader>wd", "<cmd>SessionDelete<CR>", desc = "Session [d]elete" },
  },
  config = function()
    require("auto-session").setup {
      -- restore on demand from the nvdash page ("l" / "w") instead of at startup
      auto_restore = false,
      -- don't overwrite a saved session when only the dashboard is open
      bypass_save_filetypes = { "nvdash" },
      continue_restore_on_error = false,
      pre_restore_cmds = { "silent! %bdelete!" },
    }
  end,
}
