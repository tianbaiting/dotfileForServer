return {
  {
    "folke/noice.nvim",
    opts = function(_, opts)
      opts.cmdline = opts.cmdline or {}
      opts.cmdline.format = opts.cmdline.format or {}

      for _, format in ipairs({ "cmdline", "search_down", "search_up", "filter", "lua", "calculator" }) do
        if opts.cmdline.format[format] then
          opts.cmdline.format[format].lang = nil
        end
      end
    end,
    config = function(_, opts)
      if vim.o.filetype == "lazy" then
        vim.cmd([[messages clear]])
      end

      require("noice").setup(opts)

      local treesitter = require("noice.text.treesitter")
      local original_get_query = treesitter.get_query

      treesitter.get_query = function(lang)
        local ok, query = pcall(original_get_query, lang)
        if not ok then
          return nil
        end
        return query
      end
    end,
  },
}
