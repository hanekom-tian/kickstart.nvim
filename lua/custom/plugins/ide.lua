-- IDE pack: JetBrains-ish quality-of-life plugins, not tied to any language
local function gh(repo) return 'https://github.com/' .. repo end

-- Problems panel (like IntelliJ’s “Problems” / “Inspection Results”)
vim.pack.add { gh 'folke/trouble.nvim' }
require('trouble').setup {}
vim.keymap.set('n', '<leader>xx', '<cmd>Trouble diagnostics toggle<cr>', { desc = 'Diagnostics (workspace)' })
vim.keymap.set('n', '<leader>xX', '<cmd>Trouble diagnostics toggle filter.buf=0<cr>', { desc = 'Diagnostics (file)' })
vim.keymap.set('n', '<leader>xq', '<cmd>Trouble quickfix toggle<cr>', { desc = 'Quickfix' })
vim.keymap.set('n', 'gR', '<cmd>Trouble lsp toggle focus=false win.position=right<cr>', { desc = 'LSP references' })

-- Toggle terminal (tool windows)
vim.pack.add { { src = gh 'akinsho/toggleterm.nvim', version = vim.version.range '*' } }
require('toggleterm').setup { direction = 'horizontal', size = 12 }
vim.keymap.set('n', '<leader>t', '<cmd>ToggleTerm<cr>', { desc = 'Toggle terminal' })

-- Tasks runner (great with your Makefile targets)
vim.pack.add { gh 'stevearc/overseer.nvim' }
require('overseer').setup {}

-- Small JetBrains-ish quality-of-life
-- (todo-comments.nvim is now set up in init.lua)
vim.pack.add {
  { src = gh 'kylechui/nvim-surround', version = vim.version.range '*' }, -- Surround text objects (like IntelliJ's "surround with")
  gh 'ray-x/lsp_signature.nvim', -- Parameter hints while you type
}
require('nvim-surround').setup {}
require('lsp_signature').setup {}
