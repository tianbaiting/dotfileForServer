th.git = th.git or {}
th.git.modified_sign = "[M]"
th.git.added_sign = "[A]"
th.git.deleted_sign = "[D]"
th.git.updated_sign = "[U]"
th.git.untracked_sign = "[?]"
th.git.ignored_sign = "[I]"

local git_order = 1500
require("git"):setup { order = git_order }

-- [EN] Reserve the Git column on clean rows so dates and sizes remain aligned. / [CN] 为干净文件预留 Git 列，使日期和大小保持对齐。
for _, child in ipairs(Linemode._children) do
	if child.order == git_order then
		local render_git = child[1]
		child[1] = function(self)
			local sign = ui.Line(render_git(self))
			return ui.Line { sign, string.rep(" ", math.max(0, 4 - sign:width())) }
		end
	end
end
