return {
  {
    "folke/snacks.nvim",
    opts = {
      -- Kitty graphics protocol; without ImageMagick only PNG is shown.
      image = { enabled = true },
      picker = {
        sources = {
          files = {
            hidden = true,
          },
        },
      },
    },
  },
}
