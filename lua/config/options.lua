vim.g.mapleader = ' '
vim.g.maplocalleader = ' '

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
vim.opt.relativenumber = true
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
