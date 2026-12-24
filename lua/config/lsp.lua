-- Official LSP setup (Neovim 0.11+): vim.lsp.config + vim.lsp.enable
-- Server configs (lsp/*.lua) come from the nvim-lspconfig repo on runtimepath.

-- Parameter name inlay hints (merged with runtime server configs)
vim.lsp.config('gopls', {
  settings = { gopls = { hints = { parameterNames = true } } },
})
vim.lsp.config('lua_ls', {
  settings = { Lua = { hint = { enable = true, paramName = 'All' } } },
})
vim.lsp.config('rust_analyzer', {
  settings = { ['rust-analyzer'] = { inlayHints = { parameterHints = { enable = true } } } },
})

vim.lsp.enable({ 'gopls', 'lua_ls', 'rust_analyzer' })

-- Show full diagnostics in a floating window when the cursor rests on an error line
vim.api.nvim_create_autocmd('CursorHold', {
  group = vim.api.nvim_create_augroup('ConfigDiagnosticFloat', { clear = true }),
  callback = function()
    if vim.fn.mode() ~= 'n' then
      return
    end
    local lnum = vim.api.nvim_win_get_cursor(0)[1] - 1
    if #vim.diagnostic.get(0, { lnum = lnum }) == 0 then
      return
    end
    vim.diagnostic.open_float({ scope = 'line', focus = false })
  end,
  desc = 'Show diagnostics on CursorHold',
})

vim.api.nvim_create_autocmd('LspAttach', {
  group = vim.api.nvim_create_augroup('ConfigLspAttach', { clear = true }),
  callback = function(args)
    local buf = args.buf
    local function bmap(lhs, rhs, desc)
      vim.keymap.set('n', lhs, rhs, { buffer = buf, desc = desc })
    end

    bmap('K', vim.lsp.buf.hover, 'Hover')
    bmap('gd', vim.lsp.buf.definition, 'Goto definition')
    bmap('gD', vim.lsp.buf.declaration, 'Goto declaration')
    bmap('gy', vim.lsp.buf.type_definition, 'Goto type definition')
    bmap('gri', vim.lsp.buf.implementation, 'Goto implementation')
    bmap('grr', function()
      require('fzf-lua').lsp_references()
    end, 'References')
    bmap('grn', vim.lsp.buf.rename, 'Rename')
    bmap('gra', vim.lsp.buf.code_action, 'Code action')
    bmap(']d', function()
      vim.diagnostic.jump({ count = 1, float = true })
    end, 'Next diagnostic')
    bmap('[d', function()
      vim.diagnostic.jump({ count = -1, float = true })
    end, 'Prev diagnostic')

    vim.lsp.inlay_hint.enable(true, { bufnr = buf })
  end,
})
