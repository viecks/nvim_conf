vim.g.mapleader = ' '
vim.g.maplocalleader = ' '

-- vim-visual-multi: vim-multiple-cursors style <C-n>/<C-x>
vim.g.VM_maps = {
  ['Find Under'] = '<C-n>',
  ['Find Subword Under'] = '<C-n>',
  ['Skip Region'] = '<C-x>',
}

-- Editing (migrated from old config)
vim.opt.smartindent = true
vim.opt.shiftwidth = 4
vim.opt.tabstop = 4
vim.opt.expandtab = true
vim.opt.clipboard = 'unnamed,unnamedplus'
vim.opt.ignorecase = true
vim.opt.smartcase = true
vim.opt.completeopt = 'menuone,fuzzy,noinsert'

-- Look & feel
vim.opt.termguicolors = true
vim.opt.cursorline = true
vim.opt.number = true
vim.opt.relativenumber = false
vim.opt.signcolumn = 'yes'
vim.opt.scrolloff = 4
vim.opt.smoothscroll = true
vim.opt.pumheight = 12
vim.opt.winborder = 'rounded'
vim.opt.laststatus = 3
vim.opt.updatetime = 300

-- Diagnostics: inline long text disabled; full message shown via CursorHold float
vim.diagnostic.config({
  virtual_text = false,
  severity_sort = true,
  float = {
    border = 'rounded',
    source = true,
    severity_sort = true,
  },
})

-- Migrated from 6-autocmd.lua: don't continue comments with o/O
vim.api.nvim_create_autocmd('FileType', {
  pattern = { '*' },
  callback = function()
    vim.opt_local.formatoptions:remove({ 'o' })
  end,
  desc = "Don't auto-comment",
})
