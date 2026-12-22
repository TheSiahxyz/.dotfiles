return {
	{ "nvim-lua/plenary.nvim" },
	{
		"aserowy/tmux.nvim",
		config = function()
			require("tmux").setup({
				copy_sync = {
					-- enables copy sync. by default, all registers are synchronized.
					-- to control which registers are synced, see the `sync_*` options.
					enable = false,

					-- ignore specific tmux buffers e.g. buffer0 = true to ignore the
					-- first buffer or named_buffer_name = true to ignore a named tmux
					-- buffer with name named_buffer_name :)
					ignore_buffers = { empty = false },

					-- TMUX >= 3.2: all yanks (and deletes) will get redirected to system
					-- clipboard by tmux
					redirect_to_clipboard = false,

					-- offset controls where register sync starts
					-- e.g. offset 2 lets registers 0 and 1 untouched
					register_offset = 0,

					-- overwrites vim.g.clipboard to redirect * and + to the system
					-- clipboard using tmux. If you sync your system clipboard without tmux,
					-- disable this option!
					sync_clipboard = true,

					-- synchronizes registers *, +, unnamed, and 0 till 9 with tmux buffers.
					sync_registers = true,

					-- synchronizes registers when pressing p and P.
					sync_registers_keymap_put = true,

					-- synchronizes registers when pressing (C-r) and ".
					sync_registers_keymap_reg = true,

					-- syncs deletes with tmux clipboard as well, it is adviced to
					-- do so. Nvim does not allow syncing registers 0 and 1 without
					-- overwriting the unnamed register. Thus, ddp would not be possible.
					sync_deletes = true,

					-- syncs the unnamed register with the first buffer entry from tmux.
					sync_unnamed = true,
				},
				navigation = {
					-- cycles to opposite pane while navigating into the border
					cycle_navigation = false,

					-- enables default keybindings (C-hjkl) for normal mode
					enable_default_keybindings = true,

					-- prevents unzoom tmux when navigating beyond vim border
					persist_zoom = true,
				},
				resize = {
					-- enables default keybindings (A-hjkl) for normal mode
					enable_default_keybindings = false,

					-- sets resize steps for x axis
					resize_step_x = 2,

					-- sets resize steps for y axis
					resize_step_y = 2,
				},
			})

			-- Inside herdr (no tmux), tmux.nvim cannot leave nvim at a window edge.
			-- Fall back to herdr's pane focus so <C-hjkl> crosses into herdr splits.
			-- herdr's tmux-keys.sh forwards <C-hjkl> to nvim when it is the foreground app.
			if vim.env.HERDR_PANE_ID and not vim.env.TMUX then
				local tmux = require("tmux")
				local herdr = vim.env.HERDR_BIN_PATH or "herdr"
				local moves = {
					move_left = { "h", "left" },
					move_bottom = { "j", "down" },
					move_top = { "k", "up" },
					move_right = { "l", "right" },
				}
				for name, move in pairs(moves) do
					tmux[name] = function()
						local win = vim.api.nvim_get_current_win()
						vim.cmd("wincmd " .. move[1])
						if vim.api.nvim_get_current_win() == win then
							vim.system({ herdr, "pane", "focus", "--direction", move[2], "--pane", vim.env.HERDR_PANE_ID })
						end
					end
				end

				-- Likewise for <C-arrows>: with no nvim window beside this one on that axis,
				-- there is nothing to resize in nvim, so resize the herdr pane instead.
				-- Keep the amount in sync with herdr's tmux-keys.sh.
				local resizes = {
					resize_left = { "h", "l", "left" },
					resize_bottom = { "j", "k", "down" },
					resize_top = { "j", "k", "up" },
					resize_right = { "h", "l", "right" },
				}
				for name, resize in pairs(resizes) do
					local resize_nvim = tmux[name]
					tmux[name] = function(...)
						local win = vim.fn.winnr()
						if vim.fn.winnr(resize[1]) == win and vim.fn.winnr(resize[2]) == win then
							vim.system({
								herdr, "pane", "resize",
								"--direction", resize[3],
								"--amount", "0.02",
								"--pane", vim.env.HERDR_PANE_ID,
							})
						else
							resize_nvim(...)
						end
					end
				end
			end

			vim.keymap.set("i", "<C-h>", "<cmd>lua require('tmux').move_left()<cr>", { desc = "Move to left" })
			vim.keymap.set("i", "<C-l>", "<cmd>lua require('tmux').move_right()<cr>", { desc = "Move to right" })
			-- <C-j>/<C-k> are shared with LuaSnip choice cycling (see plugins/snippets.lua).
			-- Handle both here so the behaviour does not depend on plugin load order.
			vim.keymap.set("i", "<C-j>", function()
				local ls = package.loaded["luasnip"]
				if ls and ls.choice_active() then
					ls.change_choice(1)
				else
					require("tmux").move_bottom()
				end
			end, { silent = true, desc = "Next snippet choice or move to bottom" })
			vim.keymap.set("i", "<C-k>", function()
				local ls = package.loaded["luasnip"]
				if ls and ls.choice_active() then
					ls.change_choice(-1)
				else
					require("tmux").move_top()
				end
			end, { silent = true, desc = "Previous snippet choice or move to top" })
			vim.keymap.set("n", "<C-left>", function()
				require("tmux").resize_left()
			end, { desc = "Decrease window width" })
			vim.keymap.set("n", "<C-down>", function()
				require("tmux").resize_bottom()
			end, { desc = "Decrease window height" })
			vim.keymap.set("n", "<C-up>", function()
				require("tmux").resize_top()
			end, { desc = "Increase window height" })
			vim.keymap.set("n", "<C-right>", function()
				require("tmux").resize_right()
			end, { desc = "Increase window width" })
		end,
	},
}
