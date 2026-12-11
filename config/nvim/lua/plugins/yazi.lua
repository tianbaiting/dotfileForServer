return {
  {
    "mikavilpas/yazi.nvim",
    event = "VeryLazy",
    dependencies = {
      "nvim-lua/plenary.nvim",
    },
    opts = {
      open_for_directories = false,
      keymaps = {
        show_help = "<f1>",
      },
    },
    keys = {
      { "<leader>fy", "<cmd>Yazi<cr>", desc = "Yazi (Current File)" },
      { "<leader>fY", "<cmd>Yazi cwd<cr>", desc = "Yazi (CWD)" },
    },
  },
}
