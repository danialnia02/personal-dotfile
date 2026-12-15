return {
  "nvim-treesitter/nvim-treesitter",
  build = ":TSUpdate",
  dependencies = {
    { "windwp/nvim-ts-autotag", opts = {} },
  },
  lazy = true,
  opts = {
    indent = { enable = true },
    highlight = {
      enable = true,
      disable = { "markdown" },
    },
  },
  config = function()
    require("nvim-treesitter").setup {}
    require("nvim-treesitter.configs").setup {
      ensure_installed = { "sql", "xml", "php", "c", "cpp", "java", "json", "c_sharp", "http" },
    }
    -- fence names used in the notes that differ from the parser name
    for fence, lang in pairs { mysql = "sql", js = "javascript", assembly = "asm", cs = "c_sharp" } do
      vim.treesitter.language.register(lang, fence)
    end
  end,
}
