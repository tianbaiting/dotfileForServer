-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Server subset of the desktop keymaps: markdown/PDF/image preview (spark, pdfbuffer) need a desktop.

local map = vim.keymap.set

local function buffer_dir()
  local name = vim.api.nvim_buf_get_name(0)
  if name == "" then
    return vim.uv.cwd()
  end
  local dir = vim.fs.dirname(vim.fs.normalize(name))
  return (dir ~= "" and dir) or vim.uv.cwd()
end

map("n", "<leader>fD", function()
  Snacks.terminal(nil, { cwd = buffer_dir() })
end, { desc = "Terminal (Buffer Dir)" })
