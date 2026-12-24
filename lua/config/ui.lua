-- Colorscheme
require('catppuccin').setup({
  flavour = 'mocha',
  integrations = {
    blink_cmp = true,
    trouble = true,
    fzf = true,
    mini = { enabled = true },
  },
  custom_highlights = {
    Visual = { bg = '#585b70', style = { 'bold' } },
    VM_Cursor = { bg = '#585b70', style = { 'bold' } },
    VM_Extend = { bg = '#6c7086', style = { 'bold' } },
    VM_Insert = { bg = '#585b70', style = { 'bold' } },
    VM_Mono = { bg = '#74c7ec', fg = '#11111b', style = { 'bold' } },
  },
})
vim.cmd.colorscheme('catppuccin-mocha')

-- mini.nvim (basics = historical settings/mappings, plus 4 UI modules)
require('mini.basics').setup({
  options = { extra_ui = false, win_borders = 'bold' },
  mappings = { windows = true, move_with_alt = true },
  autocommands = { relnum_in_visual_mode = true },
})

require('mini.icons').setup()
MiniIcons.mock_nvim_web_devicons()

require('mini.notify').setup()
vim.notify = MiniNotify.make_notify()

require('mini.statusline').setup({ use_icons = true })

require('mini.clue').setup({
  clues = {
    require('mini.clue').gen_clues.builtin_completion(),
    require('mini.clue').gen_clues.g(),
    require('mini.clue').gen_clues.marks(),
    require('mini.clue').gen_clues.registers({ show_contents = true }),
    require('mini.clue').gen_clues.windows({ submode_resize = true }),
    require('mini.clue').gen_clues.z(),
    { mode = 'n', keys = '<leader>b', desc = '+Buffers' },
    { mode = 'n', keys = '<leader>c', desc = '+Code' },
    { mode = 'n', keys = '<leader>f', desc = '+Files' },
    { mode = 'n', keys = '<leader>fg', desc = '+Git Files' },
    { mode = 'n', keys = '<leader>g', desc = '+Git' },
    { mode = 'n', keys = '<leader>m', desc = '+Mini/System' },
    { mode = 'n', keys = '<leader>s', desc = '+Search' },
    { mode = 'n', keys = '<leader>q', desc = '+Quit' },
    { mode = 'n', keys = '<leader>w', desc = '+Window' },
    { mode = 'n', keys = '<leader>x', desc = '+Trouble' },
  },
  triggers = {
    { mode = 'n', keys = '<Leader>' },
    { mode = 'n', keys = '[' },
    { mode = 'n', keys = ']' },
    { mode = 'n', keys = 'g' },
    { mode = 'x', keys = 'g' },
    { mode = 'n', keys = "'" },
    { mode = 'n', keys = '`' },
    { mode = 'x', keys = "'" },
    { mode = 'x', keys = '`' },
    { mode = 'n', keys = '"' },
    { mode = 'x', keys = '"' },
    { mode = 'i', keys = '<C-r>' },
    { mode = 'c', keys = '<C-r>' },
    { mode = 'n', keys = '<C-w>' },
    { mode = 'n', keys = 'z' },
    { mode = 'x', keys = 'z' },
  },
  window = {
    delay = 300,
    config = { width = 'auto' },
  },
})

-- LSP list UI
require('trouble').setup({})

-- Completion (VSCode-like: super-tab)
require('blink.cmp').setup({
  keymap = {
    preset = 'super-tab',
    ['<CR>'] = { 'accept', 'fallback' },
  },
  appearance = { nerd_font_variant = 'mono' },
  completion = {
    documentation = { auto_show = true },
  },
  signature = {
    enabled = true,
    trigger = {
      show_on_keyword = true,
      show_on_accept = true,
    },
    window = { border = 'rounded' },
  },
  fuzzy = { implementation = 'lua' },
  sources = { default = { 'lsp', 'path', 'snippets', 'buffer' } },
})

-- Pickers
require('fzf-lua').setup({})
