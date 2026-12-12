return {
  {
    "craftzdog/solarized-osaka.nvim",
    lazy = false,
    priority = 1000,
    opts = {
      transparent = true,
    },
  },

  {
    "LazyVim/LazyVim",
    opts = {
      colorscheme = "solarized-osaka",
    },
  },

  { "akinsho/bufferline.nvim", version = "*", dependencies = "nvim-tree/nvim-web-devicons", enabled = false },
  { "nvim-lualine/lualine.nvim", enabled = false },
  { "folke/noice.nvim", enabled = false },

  {
    "snacks.nvim",
    opts = {
      indent = { enabled = false },
      picker = {
        sources = {
          files = {
            exclude = { "build", ".idea", ".cache", "node_modules" },
          },
        },
      },
    },
  },
}
