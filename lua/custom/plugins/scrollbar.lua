-- Scrollbar with marks for git changes, diagnostics and search matches
vim.pack.add { 'https://github.com/petertriho/nvim-scrollbar' }

require('scrollbar').setup {
  scrollbar = { preset = 'intellij' },
  providers = { gitsigns = true },
}
