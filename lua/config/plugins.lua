local gh = function(repo)
  return 'https://github.com/' .. repo
end

vim.pack.add({
  { src = gh('echasnovski/mini.nvim') },
  { src = gh('catppuccin/nvim'), name = 'catppuccin' },
  { src = gh('folke/trouble.nvim') },
  { src = gh('ibhagwan/fzf-lua') },
  { src = gh('Saghen/blink.lib') },
  { src = gh('Saghen/blink.cmp') },
  { src = gh('neovim/nvim-lspconfig') },
  { src = gh('mg979/vim-visual-multi') },
})
