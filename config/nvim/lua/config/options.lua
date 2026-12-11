-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here

vim.g.matchparen_disable_cursor_hl = 1

vim.opt.clipboard = "unnamedplus"

-- [EN] Detect SSH sessions through any populated SSH identity variable / [CN] 通过任一非空 SSH 身份变量识别远程会话
if (vim.env.SSH_TTY or "") ~= "" or (vim.env.SSH_CLIENT or "") ~= "" or (vim.env.SSH_CONNECTION or "") ~= "" then
  vim.g.clipboard = "osc52"
end
