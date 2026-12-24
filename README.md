# Neovim 配置（轻量 / 官方 LSP）

基于 Neovim 0.13 的轻量配置：插件用内置 `vim.pack` + 锁文件管理，LSP 用官方 `vim.lsp.config` / `vim.lsp.enable`，展示层为 trouble.nvim + fzf-lua + blink.cmp，视觉基座为 catppuccin + mini.nvim。

## 文件结构

```
init.lua                 # 入口，依次加载 5 个模块
lua/config/options.lua   # 基础选项、诊断浮窗、vim-visual-multi 键位
lua/config/plugins.lua   # vim.pack 插件清单（8 个仓库）
lua/config/ui.lua        # catppuccin / mini / trouble / blink.cmp / fzf-lua
lua/config/lsp.lua       # 官方 LSP 配置、inlay hint、CursorHold 诊断浮窗
lua/config/keymaps.lua   # leader 映射、fzf/trouble 入口、tmux 窗格导航
nvim-pack-lock.json      # 插件版本锁，首次启动自动安装
```

## 新机安装

### 1. 基础依赖

- Neovim **>= 0.13**（`vim.pack`、`vim.lsp.config`、`vim.snippet`、blink.cmp v2 所需）
  - macOS：`brew install neovim`
  - Linux：官方 release tarball / AppImage，或发行版源（确认版本）
- `git`（`vim.pack` 拉取插件）
- `fzf`（fzf-lua 运行时需要）：`brew install fzf`
- 终端 Nerd Font（mini.icons / blink.cmp 图标显示；缺少只影响图标）
- 剪贴板：macOS 自带；Linux 需 `xclip` 或 `wl-clipboard`
- 可选：`tmux`（`<C-h/j/k/l>` 跨 vim/tmux 切窗，检测 `$TMUX`，无需插件）

### 2. 语言 LSP 二进制（按需安装）

| 语言 | 二进制 | 安装 |
| --- | --- | --- |
| Go | `gopls` | `go install golang.org/x/tools/gopls@latest` 或 `brew install gopls` |
| Lua | `lua-language-server` | `brew install lua-language-server`（Linux 可下载 release 将 `bin/lua-language-server` 放入 `PATH`） |
| Rust | `rust-analyzer` | `rustup component add rust-analyzer` |

未安装的 server 会被静默跳过，不影响启动。三者均在 `lua/config/lsp.lua` 中通过 `vim.lsp.enable({ 'gopls', 'lua_ls', 'rust_analyzer' })` 启用，配置来自仓库内 nvim-lspconfig 的 `lsp/*.lua`。

### 3. 放置配置

```bash
git clone git@github.com:viecks/nvim_conf.git ~/.config/nvim
```

或在已有机器打包迁移：

```bash
tar czf nvim-config.tgz -C ~/.config nvim
mkdir -p ~/.config && tar xzf nvim-config.tgz -C ~/.config
```

### 4. 首次启动

```bash
nvim --headless +qa   # 按 nvim-pack-lock.json 自动安装 8 个插件
nvim                  # 正常使用
```

插件安装到 `~/.local/share/nvim/site/pack/core/opt/`，无需手工复制；更新用 `:packupdate`（映射 `<leader>mdu`）。

### 5. 验证

```bash
nvim --headless +qa
```

- 退出码为 0
- `:checkhealth vim.lsp` 无 error
- 打开 `.go` / `.lua` / `.rs` 后 `:lua =vim.lsp.get_clients({bufnr=0})` 能看到对应 client
- 输入函数名出现补全菜单，`<CR>` / `<Tab>` 接受；接受后自动弹签名浮窗；诊断长消息在光标停留（`updatetime=300`）时以圆角浮窗显示
- 多光标（vim-visual-multi）：光标放到词上按 `<C-n>` 选中并追加下一个匹配，`<C-x>` 跳过当前匹配，`c` 修改全部选区，`Esc` 退出

## 插件（8 个仓库，由 vim.pack + lock 管理）

- echasnovski/mini.nvim（basics / icons / notify / statusline / clue）
- catppuccin/nvim
- folke/trouble.nvim
- ibhagwan/fzf-lua
- Saghen/blink.cmp + Saghen/blink.lib
- neovim/nvim-lspconfig（仅作为 `lsp/*.lua` 配置仓库）
- mg979/vim-visual-multi（多光标；`options.lua` 中把 Skip Region 映射为 `<C-x>`，Find Under 为 `<C-n>`）

## 卸载

删除 `~/.config/nvim` 与 `~/.local/share/nvim/site/pack/core` 即可。
