return {
  {
    "folke/snacks.nvim",
    opts = {
      terminal = {
        win = {
          keys = {
            nav_j = false,
          },
        },
      },
      picker = {
        sources = {
          explorer = { hidden = true, ignored = true },
        },
      },
    },
  },
}
