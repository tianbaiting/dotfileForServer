-- Kitty images through tmux. snacks only wraps for tmux when $TMUX is set, and
-- then once; `kitty-tmux-depth` (dotfileForServer/bin) also counts a local tmux
-- seen through ssh ($TERM=tmux-*) and nested tmux (local tmux -> ssh -> tmux).
local function tmux_kitty_depth()
  if vim.fn.executable("kitty-tmux-depth") == 0 then
    return 0
  end
  local depth = tonumber(vim.trim(vim.fn.system({ "kitty-tmux-depth" }))) or 0
  if depth == 0 or (depth == 1 and vim.env.TMUX) then
    return 0 -- snacks handles these itself
  end
  vim.fn.system({ "kitty-tmux-depth", "--kitty" })
  return vim.v.shell_error == 0 and depth or 0
end

local function wrap_for_tmux(depth)
  return function(data)
    for _ = 1, depth do
      data = "\027Ptmux;" .. data:gsub("\027", "\027\027") .. "\027\\"
    end
    return data
  end
end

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
  {
    "folke/snacks.nvim",
    -- Runs while snacks loads, before its setup: patch the image writer.
    opts = function()
      local depth = tmux_kitty_depth()
      if depth == 0 then
        return
      end
      vim.env.SNACKS_KITTY = "1" -- tmux answers the terminal query, so snacks cannot see kitty
      local terminal = require("snacks.image.terminal")
      local transform, write = wrap_for_tmux(depth), terminal.write
      terminal.write = function(data)
        terminal.transform = transform -- detection may have installed a one-layer wrapper
        return write(data)
      end
    end,
  },
}
