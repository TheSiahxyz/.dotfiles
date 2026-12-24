local M = {}

--- Go to another diagnostic and show it in a float
--- (replaces the deprecated vim.diagnostic.goto_next/goto_prev)
function M.jump(count, severity)
	vim.diagnostic.jump({
		count = count * vim.v.count1,
		severity = severity,
		on_jump = function(diagnostic, bufnr)
			if diagnostic then
				vim.diagnostic.open_float({ bufnr = bufnr, scope = "cursor", focus = false })
			end
		end,
	})
end

return M
