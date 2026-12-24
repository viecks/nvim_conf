local map = function(mode, lhs, rhs, desc, opts)
  opts = opts or {}
  opts.desc = desc
  vim.keymap.set(mode, lhs, rhs, opts)
end

local L = function(key)
  return '<leader>' .. key
end

local fzf = function(name)
  return function(...)
    require('fzf-lua')[name](...)
  end
end

-- Only run LSP actions when a client is attached to the current buffer
local lsp_call = function(fn)
  return function()
    if #vim.lsp.get_clients({ bufnr = 0 }) == 0 then
      vim.notify('No LSP client for this buffer', vim.log.levels.WARN)
      return
    end
    fn()
  end
end

local files_bufdir = function()
  local dir = vim.fn.expand('%:p:h')
  if dir == '' then
    dir = vim.fn.getcwd()
  end
  require('fzf-lua').files({ cwd = dir })
end

local trouble = function(args)
  return function()
    vim.cmd('Trouble ' .. args)
  end
end

-- Frequently used
map('n', L(' '), fzf('live_grep'), 'Live grep')
map('n', L(','), fzf('buffers'), 'Switch buffer')
map('n', 'H', '<Cmd>bprevious<CR>', 'Prev buffer')
map('n', 'L', '<Cmd>bnext<CR>', 'Next buffer')
map('n', 'gr', lsp_call(fzf('lsp_references')), 'References (LSP)')

-- Code (LSP)
map('n', L('ca'), lsp_call(vim.lsp.buf.code_action), 'Code action')
map('n', L('cc'), '<Cmd>checkhealth vim.lsp<CR>', 'LSP health')
map('n', L('cd'), lsp_call(vim.lsp.buf.definition), 'Goto definition')
map('n', L('cD'), lsp_call(vim.lsp.buf.declaration), 'Goto declaration')
map('n', L('ci'), lsp_call(vim.lsp.buf.implementation), 'Goto implementation')
map('n', L('cj'), function() vim.diagnostic.jump({ count = 1, float = true }) end, 'Next diagnostic')
map('n', L('ck'), function() vim.diagnostic.jump({ count = -1, float = true }) end, 'Prev diagnostic')
map('n', L('cl'), lsp_call(vim.lsp.codelens.run), 'Run codelens')
map('n', L('cL'), lsp_call(vim.lsp.codelens.refresh), 'Refresh codelens')
map('n', L('cR'), lsp_call(vim.lsp.buf.rename), 'Rename')
map('n', L('cr'), lsp_call(fzf('lsp_references')), 'References')
map('n', L('cs'), lsp_call(fzf('lsp_document_symbols')), 'Symbols (current)')
map('n', L('cS'), lsp_call(fzf('lsp_live_workspace_symbols')), 'Symbols (all)')
map('n', L('cy'), lsp_call(fzf('lsp_typedefs')), 'Goto type definition')

-- Trouble (diagnostics / symbols sidebar)
map('n', L('xx'), trouble('diagnostics toggle'), 'Diagnostics (Trouble)')
map('n', L('xX'), trouble('diagnostics toggle filter.buf=0'), 'Diagnostics buffer (Trouble)')
map('n', L('xs'), trouble('symbols toggle focus=false'), 'Symbols (Trouble)')

-- Buffer
map('n', L('ba'), '<Cmd>b#<CR>', 'Alternate buffer')
map('n', L('bd'), '<Cmd>bdelete<CR>', 'Delete buffer')
map('n', L('bD'), '<Cmd>%bd|e#|bd#<CR>', 'Delete other buffers')
map('n', L('bw'), '<Cmd>bwipeout<CR>', 'Wipeout buffer')

-- File
map('n', L('ff'), files_bufdir, 'File directory')
map('n', L('fF'), fzf('files'), 'Find files')
map('n', L('fb'), fzf('buffers'), 'Find buffers')
map('n', L('fc'), function()
  require('fzf-lua').files({ cwd = vim.fn.stdpath('config') })
end, 'Find config file')
map('n', L('fgg'), fzf('git_files'), 'Find git files')
map('n', L('fr'), fzf('oldfiles'), 'Find recent files')

-- Git
map('n', L('gb'), fzf('git_blame'), 'Git blame')
map('n', L('gc'), fzf('git_commits'), 'Commits (all)')
map('n', L('gl'), fzf('git_commits'), 'Git history')

-- Mini / System
map('n', L('mh'), '<Cmd>lua MiniNotify.show_history()<CR>', 'Show notifications')
map('n', L('mdu'), '<Cmd>packupdate<CR>', 'Update plugins (vim.pack)')
map('n', L('mcu'), '<Cmd>NvimConfUpdate<CR>', 'Update config (git + plugins)')

-- Search
map('n', L('s"'), fzf('registers'), 'Search registers')
map('n', L('sb'), fzf('lines'), 'Lines (all)')
map('n', L('sB'), fzf('blines'), 'Lines (current)')
map('n', L('sc'), fzf('history'), 'Search history')
map('n', L('sC'), fzf('commands'), 'Search commands')
map('n', L('sd'), fzf('diagnostics_workspace'), 'Diagnostic workspace')
map('n', L('sD'), fzf('diagnostics_document'), 'Diagnostic buffer')
map('n', L('sg'), fzf('live_grep'), 'Search files')
map('n', L('sh'), fzf('helptags'), 'Search help')
map('n', L('sH'), fzf('highlights'), 'Search highlight groups')
map('n', L('sk'), fzf('keymaps'), 'Search keymaps')
map('n', L('so'), fzf('nvim_options'), 'Search options')
map('n', L('sr'), fzf('resume'), 'Resume picker')
map('n', L('ss'), fzf('colorschemes'), 'Search colorschemes')
map('n', L('st'), function()
  require('fzf-lua').grep({ search = 'TODO|FIXME|HACK|NOTE:' })
end, 'Search todo/fixme/hack/note')

-- Quit
map('n', L('qq'), '<Cmd>qa<CR>', 'Quit all')

-- Window
local zoom_restore
map('n', L('wz'), function()
  if zoom_restore then
    vim.cmd(zoom_restore)
    zoom_restore = nil
  else
    zoom_restore = vim.fn.winrestcmd()
    vim.cmd('wincmd |')
    vim.cmd('wincmd _')
  end
end, 'Zoom window')

local toggle_qf = function(kind)
  return function()
    local list = kind == 'c' and vim.fn.getqflist({ winid = 0 }) or vim.fn.getloclist(0, { winid = 0 })
    if list.winid ~= 0 then
      vim.cmd(kind .. 'close')
    else
      vim.cmd(kind .. 'open')
    end
  end
end
map('n', L('wl'), toggle_qf('l'), 'Open location list')
map('n', L('wq'), toggle_qf('c'), 'Open quickfix')

-- Close quickfix/location-list window with Esc (in addition to :q)
vim.api.nvim_create_autocmd('FileType', {
  pattern = 'qf',
  group = vim.api.nvim_create_augroup('ConfigQuickfixEsc', { clear = true }),
  callback = function(args)
    vim.keymap.set('n', '<Esc>', function()
      if vim.fn.winnr('$') > 1 then
        vim.cmd('close')
      end
    end, { buffer = args.buf, silent = true, desc = 'Close quickfix window' })
  end,
})

-- Window / tmux navigation (replaces nvim-tmux-navigation)
local tmux_dirs = { h = 'L', j = 'D', k = 'U', l = 'R' }
local win_cmds = { h = 'wincmd h', j = 'wincmd j', k = 'wincmd k', l = 'wincmd l' }
for dir, tmux_dir in pairs(tmux_dirs) do
  map('n', '<C-' .. dir .. '>', function()
    local prev = vim.api.nvim_get_current_win()
    vim.cmd(win_cmds[dir])
    if vim.api.nvim_get_current_win() == prev and vim.env.TMUX and vim.env.TMUX ~= '' then
      vim.system({ 'tmux', 'select-pane', '-' .. tmux_dir }, { stdout = false, stderr = false })
    end
  end, 'Navigate window / tmux pane')
end
