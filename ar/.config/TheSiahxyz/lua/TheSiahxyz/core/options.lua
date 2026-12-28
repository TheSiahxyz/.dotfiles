vim.g.have_nerd_font = true
-- vim.g.netrw_browse_split = 0
-- vim.g.netrw_banner = 1
-- vim.g.netrw_browsex_viewer = "xdg-open"
-- vim.g.netrw_liststyle = 0
-- vim.g.netrw_list_hide = "^.git"
-- vim.g.netrw_winsize = 25
-- vim.g.loaded_netrw = 1
-- vim.g.loaded_netrwPlugin = 1
vim.g.mapleader = " "
vim.g.maplocalleader = "\\"
vim.g.python3_host_prog = vim.fn.expand("~/.local/share/venvs/nvim/bin/python")
vim.o.sessionoptions = "blank,buffers,curdir,folds,help,tabpages,winsize,winpos,terminal,localoptions"
vim.opt.backup = false
vim.opt.breakindent = true
vim.opt.conceallevel = 1
vim.opt.cursorline = true
vim.opt.encoding = "utf-8"
vim.opt.expandtab = true
vim.opt.fileencoding = "utf-8"
vim.opt.hlsearch = true
vim.opt.ignorecase = true
vim.opt.inccommand = "split"
vim.opt.incsearch = true
vim.opt.isfname:append("@-@")
vim.opt.list = true
vim.opt.listchars = { tab = "  ", trail = " ", nbsp = " " }
vim.opt.mouse = "a"
vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.scrolloff = 8
vim.opt.shada = "!,'100,<50,s10,h"
vim.opt.shiftwidth = 2
vim.opt.showmode = false
vim.opt.signcolumn = "yes"
vim.opt.smartcase = true
vim.opt.smartindent = true
vim.opt.softtabstop = 2
vim.opt.spell = false
vim.opt.spellfile = vim.fn.stdpath("config") .. "/spell/en.utf-8.add"
vim.opt.splitbelow = true
vim.opt.splitright = true
vim.opt.swapfile = false
vim.opt.tabstop = 2
vim.opt.termguicolors = true
vim.opt.timeoutlen = 300
vim.opt.updatetime = 300
vim.opt.undofile = true
vim.opt.undodir = os.getenv("HOME") .. "/.local/share/history/vim_history"
vim.opt.wrap = false

-- Clipboard over ssh: also send yanks to the terminal (OSC 52), so they reach the
-- PC you are sitting at. tmux and herdr keep the DISPLAY of the PC they were
-- started on, so inside them always do both.
if vim.env.TMUX or vim.env.HERDR_ENV or vim.env.SSH_TTY then
	local osc52 = require("vim.ui.clipboard.osc52")
	local has_x = vim.env.DISPLAY and vim.fn.executable("/usr/bin/xclip") == 1
	local last = {}
	local function copy(reg, selection)
		local send = osc52.copy(reg)
		return function(lines, regtype)
			last[reg] = { lines, regtype }
			send(lines)
			if has_x then
				vim.system(
					{ "/usr/bin/xclip", "-selection", selection },
					{ stdin = table.concat(lines, "\n"), stdout = false, stderr = false }
				)
			end
		end
	end
	-- st does not answer OSC 52 reads (a remote could read the clipboard), so
	-- without X return the last yank; paste local text with the terminal (alt+v).
	local function paste(reg, selection)
		return function()
			local cached = last[reg] or { { "" }, "v" }
			if not has_x then
				return cached
			end
			local out = vim.system({ "/usr/bin/xclip", "-o", "-selection", selection }):wait(2000)
			if out.code ~= 0 or out.stdout == table.concat(cached[1], "\n") then
				return cached
			end
			return vim.split(out.stdout, "\n", { plain = true })
		end
	end
	vim.g.clipboard = {
		name = "xclip + OSC 52",
		copy = { ["+"] = copy("+", "clipboard"), ["*"] = copy("*", "primary") },
		paste = { ["+"] = paste("+", "clipboard"), ["*"] = paste("*", "primary") },
	}
end
