local function get_git_root()
  local git_root = vim.fn.systemlist("git -C " .. vim.fn.getcwd() .. " rev-parse --show-toplevel 2>/dev/null")[1]
  if git_root and git_root ~= "" then
    return git_root
  end
  return nil
end

local function get_clangd_cmd()
  local research_bin = vim.fn.expand("~") .. "/micromamba/envs/anaroot-env/bin/"
  -- [EN] Prefer PATH, but allow the research installation without activating its environment. / [CN] 优先使用 PATH，同时允许在未激活环境时使用科研环境中的安装。
  local clangd_bin = vim.fn.exepath("clangd")
  if clangd_bin == "" and vim.fn.executable(research_bin .. "clangd") == 1 then
    clangd_bin = research_bin .. "clangd"
  end
  if clangd_bin == "" then clangd_bin = "clangd" end

  local cmd = {
    clangd_bin,
    "--background-index",
    "--clang-tidy",
    "--header-insertion=iwyu",
    "--completion-style=detailed",
    "--function-arg-placeholders",
    "--fallback-style=llvm",
    -- [EN] Preserve the literal glob for clangd; expanding it produces newline-separated paths. / [CN] 为 clangd 保留字面的通配符；提前展开会产生换行分隔的路径。
    "--query-driver=/usr/bin/c++,/usr/bin/g++," .. research_bin .. "clang*",
  }

  local git_root = get_git_root()
  if git_root then
    local build_path = git_root .. "/build"
    if vim.fn.isdirectory(build_path) == 1 then
      table.insert(cmd, "--compile-commands-dir=" .. build_path)
    end
  end

  return cmd
end

return {
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        clangd = {
          mason = false,
          cmd = get_clangd_cmd(),
        },
      },
    },
  },
}
