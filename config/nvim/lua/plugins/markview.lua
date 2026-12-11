-- [EN] render-latex downloads a prebuilt worker that needs glibc >= 2.34; older servers (e.g. RHEL 8) cannot run it. / [CN] render-latex 的预编译 worker 需要 glibc >= 2.34，老服务器（如 RHEL 8）无法运行。
local function glibc_at_least(major, minor)
  local ok, ffi = pcall(require, "ffi")
  if not ok then
    return true
  end
  pcall(ffi.cdef, "const char *gnu_get_libc_version(void);")
  local got, version = pcall(function()
    return ffi.string(ffi.C.gnu_get_libc_version())
  end)
  if not got then
    return true -- not glibc (musl, macOS)
  end
  local a, b = version:match("^(%d+)%.(%d+)")
  a, b = tonumber(a), tonumber(b)
  return a > major or (a == major and b >= minor)
end

return {
  {
    "AndreaCovelli/render-latex.nvim",
    branch = "kitty-unicode-placeholders",
    commit = "e84438b69d11bf51db3f457b808bc885951347c6", -- upstream PR #18
    enabled = glibc_at_least(2, 34),
    ft = "markdown",
    opts = {
      render = {
        preset = "match_text",
        inline = "conceal",
      },
    },
    init = function()
      vim.opt.conceallevel = 2
      vim.opt.concealcursor = "nc"
    end,
  },
  {
    "nvim-treesitter/nvim-treesitter",
    opts = function(_, opts)
      opts.ensure_installed = opts.ensure_installed or {}
      vim.list_extend(opts.ensure_installed, {
        "markdown",
        "markdown_inline",
        "latex",
      })
    end,
  },
}
