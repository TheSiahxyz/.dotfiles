return {
	"kristijanhusak/vim-dadbod-ui",
	dependencies = {
		{ "tpope/vim-dadbod", lazy = true },
		{ "kristijanhusak/vim-dadbod-completion", ft = { "sql", "mysql", "plsql" }, lazy = true },
	},
	cmd = {
		"DBUI",
		"DBUIToggle",
		"DBUIAddConnection",
		"DBUIFindBuffer",
	},
	init = function()
		-- Your DBUI configuration
		local home = vim.fn.expand("~")
		vim.g.db_ui_use_nerd_fonts = 1
		-- Connections contain passwords, so they live outside this public repo:
		-- { "name": "postgresql://user:password@host:port/db", ... }
		local dbs_file = home .. "/.local/share/db/connections.json"
		if vim.fn.filereadable(dbs_file) == 1 then
			local ok, dbs = pcall(vim.json.decode, table.concat(vim.fn.readfile(dbs_file), "\n"))
			if ok and type(dbs) == "table" then
				vim.g.dbs = dbs
			else
				vim.notify("Invalid JSON: " .. dbs_file, vim.log.levels.WARN)
			end
		end
		local wk = require("which-key")
		wk.add({
			mode = { "n" },
			{ "<localleader>d", group = "DB" },
		})
	end,
	config = function()
		local function db_completion()
			require("cmp").setup.buffer({ sources = { { name = "vim-dadbod-completion" } } })
		end
		vim.api.nvim_create_autocmd("FileType", {
			pattern = {
				"sql",
				"mysql",
				"plsql",
			},
			callback = function()
				vim.schedule(db_completion)
			end,
		})
	end,
	keys = {
		{ "<localleader>du", "<Cmd>DBUI<cr>", desc = "DB UI" },
		{ "<localleader>dt", "<Cmd>DBUIToggle<cr>", desc = "Toggle DB UI" },
		{ "<localleader>da", "<Cmd>DBUIAddConnection<cr>", desc = "Add connection" },
		{ "<localleader>df", "<Cmd>DBUIFindBuffer<cr>", desc = "Find buffer" },
		{ "<localleader>dr", "<Cmd>DBUIRenameBuffer<cr>", desc = "Rename buffer" },
		{ "<localleader>di", "<Cmd>DBUILastQueryInfo<cr>", desc = "Last query info" },
	},
}
