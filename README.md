# Neovim 配置（轻量 / 官方 LSP）

基于 Neovim 0.13 的轻量配置：插件用内置 `vim.pack` + 锁文件管理，LSP 用官方 `vim.lsp.config` / `vim.lsp.enable`，展示层为 fzf-lua + blink.cmp，多光标为 vim-visual-multi，视觉基座为 catppuccin + mini.nvim。

## 快速安装（macOS / Linux）

```bash
sh -c "$(curl -fsSL https://raw.githubusercontent.com/viecks/nvim_conf/main/install.sh)"
```

安装脚本会：

- 检测 macOS / 主流 Linux 发行版、CPU 架构与包管理器（brew / apt / dnf / yum / pacman / zypper / apk）
- 安装或升级 Neovim ≥ 0.13；优先包管理器，否则下载官方 release tarball 到 `~/.local/opt` 并软链到 `~/.local/bin`
- 安装 `fzf`（包管理器或 GitHub release 回退）
- 克隆配置到 `$XDG_CONFIG_HOME/nvim`（默认 `~/.config/nvim`）；已有配置先备份再替换
- 安装后的配置目录是 git 仓库：`NVIM_CONF_REF` 为分支（默认 `main`）时检出同名本地分支并跟踪 `origin/<ref>`；tag/commit 时使用 detached HEAD
- 首次启动 headless Neovim，按 `nvim-pack-lock.json` 安装 7 个锁定插件并校验 revision
- 按 `--lsp` 参数安装 LSP 二进制（默认 `auto`）
- 不修改 shell rc，不安装 git hooks；仅管理 `site/pack/core` 插件目录，其他数据目录不触碰（已知旧 mini.deps `deps` 包会移出 packpath 备份，见下文）

如果安装脚本把可执行文件放到 `~/.local/bin`（常见于没有包管理器、版本过旧或剪贴板工具缺失的场景），请确保该目录在 `PATH` 中：

```bash
export PATH="$HOME/.local/bin:$PATH"
```

### 已有配置的备份与替换

- 目标目录不存在：直接 clone 并安装。
- 目标是普通目录、普通文件或 symlink：先把新配置 clone 到同级暂存目录并校验，通过后将原目标整体移动到 `<目标>.bak.<YYYYMMDD-HHMMSS>`，再把新配置移动到位。symlink 只备份链接本身，不修改它指向的目录。
- 目标是本仓库的干净 clone：`git fetch` 后更新到 `NVIM_CONF_REF`，不产生备份。
- 目标是本仓库但有本地修改或分叉历史：默认中止并保留原状；加 `--force` 时先整体备份再替换。
- 备份名已存在时自动追加 `-1`、`-2` 等后缀，不覆盖旧备份。
- 旧配置遗留在对应数据目录 `site/pack/` 下的已知 mini.deps 包（`deps`，以及 `deps.*` 备份命名）会移动到 `site/pack/../backups/pack-<时间戳>/`，避免 `pack/*/start/*` 自动加载旧插件（如旧版 mini.nvim）并遮蔽新插件或产生兼容性警告；其他非 `core` 插件包保持原位。结果会打印 `plugins backup` 路径。
- 脚本会打印恢复命令，格式为：

```bash
rm -rf '<config_dir>' && mv '<backup_path>' '<config_dir>'
```

### 更新配置

脚本安装后的配置目录是 git 仓库（默认 `main` 跟踪 `origin/main`）。更新会拉取最新配置、自动暂存并重新应用本地未提交修改，然后按 `nvim-pack-lock.json` 同步插件；不会重新安装系统依赖或 LSP。

#### 命令行更新（推荐）

```bash
sh -c "$(curl -fsSL https://raw.githubusercontent.com/viecks/nvim_conf/main/install.sh)" -- --update
```

`sh -c` 需要 `--` 后面的 `--update` 才会把参数传给脚本。更新流程：

- 校验 `$NVIM_CONF_DIR`（默认 `~/.config/nvim`）是 `nvim_conf` 的 git clone；否则报错并提示先执行安装命令
- 以配置目录自身的 `origin` 仓库为准（`NVIM_CONF_REPO` 主要用于安装；若安装时用了自定义仓库，更新仍从该 origin 拉取）
- `git fetch` 指定的 `NVIM_CONF_REF`（默认 `main`）
- 快进到最新提交；本地有未提交修改时使用 `git stash` 暂存，更新后 `git stash pop` 自动合并
- 如果本地修改与更新冲突，保留 stash 和冲突标记，脚本以非零退出并打印冲突文件；解决后执行 `:NvimConfUpdate` 或 `nvim --headless +qa`
- 本地是干净的历史分叉（本地有提交）时不会强行覆盖，提示先手动 `git pull --rebase` 或重新安装
- 通过 headless Neovim 安装/校验 `vim.pack` 插件（要求 Neovim ≥ 0.13，缺失时会尝试安装）
- `--update` 不能和 `--force` 一起用；更新不会丢弃本地修改

#### Vim 内更新

启动 Neovim 后执行：

```vim
:NvimConfUpdate
```

或按 `<leader>mcu`（leader 是空格）。该命令异步运行当前配置目录下的 `install.sh --update`，完成后通过 `nvim-notify` 通知结果；等价于在 shell 执行上面的 `-- --update` 命令。首次使用前请确保已用脚本安装过配置（配置目录中存在 `install.sh`）；旧的非 git 配置目录需要先执行一次安装命令完成备份和转换。

#### 手动 Git 更新（可选）

也可以直接：

```bash
git -C ~/.config/nvim pull --ff-only
nvim --headless +qa   # 若 nvim-pack-lock.json 变化，同步插件
```

`git pull --ff-only` 不会自动暂存本地修改，适合没有本地改动或已手动提交改动的场景。

### 参数与环境变量

| 参数 / 变量 | 默认值 | 说明 |
| --- | --- | --- |
| `--update` | 关 | 更新已有的 git 配置并同步插件；自动 stash/恢复本地修改，跳过系统依赖和 LSP |
| `--force` | 关 | 备份并替换有本地修改/分叉历史的仓库目录（只能用于安装，不能与 `--update` 同用） |
| `--no-deps` | 关 | 跳过系统依赖与 LSP，只拉配置并校验插件 |
| `--lsp MODE` | `auto` | `auto`、`all`、`none`，或逗号列表 `go,lua,rust` |
| `--dry-run` | 关 | 只打印检测结果与计划，不修改磁盘 |
| `--help` | - | 显示帮助 |
| `NVIM_CONF_REPO` | `https://github.com/viecks/nvim_conf.git` | 配置仓库地址 |
| `NVIM_CONF_REF` | `main` | 分支、tag 或 commit；可固定版本 |
| `NVIM_CONF_DIR` | `$XDG_CONFIG_HOME/nvim` 或 `~/.config/nvim` | 配置安装目录 |
| `NVIM_VERSION` | `v0.13.0` | 官方 tarball 回退安装的 Neovim 版本 |
| `NVIM_CONF_LSP` | `auto` | `--lsp` 的默认值 |

`--lsp auto` 会安装 `lua-language-server`；仅在检测到 `go` 时安装 `gopls`，仅在检测到 `rustup` 时安装 `rust-analyzer`；不会自动安装 Go / Rust 工具链。`--lsp all` 会额外尝试通过包管理器安装缺失的 LSP。脚本结束时始终检查 `gopls` 与 `rust-analyzer`：缺失时输出 `WARN`、汇总到 `missing` 并打印安装步骤（包含先安装 Go / rustup 的提示），不影响配置与插件安装结果。同时检查 `blink.cmp` 的 Rust fuzzy 原生库；未构建时提示回退 Lua，并给出 Rust 工具链与构建命令。Nerd Font 与 Linux 剪贴板工具（`xclip` / `wl-clipboard`）只提示、不自动安装。

### 平台说明

- **macOS**：arm64 / x86_64；优先 Homebrew，没有 brew 时使用官方 release tarball 安装到 `~/.local`，不需要 sudo。
- **Debian / Ubuntu**：`apt-get`；若发行版自带的 Neovim 低于 0.13，自动改用官方 tarball。
- **Fedora / RHEL / Rocky / Alma**：`dnf`（回退 `yum`）；同样校验 Neovim 版本。
- **Arch / Manjaro**：`pacman -S --noconfirm --needed`。
- **openSUSE**：`zypper --non-interactive install`。
- **Alpine**：`apk add --no-cache`；官方 Neovim tarball 为 glibc 构建，若 apk 提供的 Neovim 低于 0.13 脚本会报错并提示从 edge/testing 安装或源码构建，不做无效安装。
- 脚本仅使用 POSIX `sh` 语法（已用 `dash -n` / `sh -n` / `shellcheck` 检查）；包管理器安装需要 sudo 时若无法提权会自动走用户级回退或跳过可选依赖。

## 手动安装（可选）

```bash
git clone https://github.com/viecks/nvim_conf.git ~/.config/nvim
nvim --headless +qa   # 按 nvim-pack-lock.json 自动安装 7 个插件
nvim
```

手动安装依赖：

- Neovim **>= 0.13**（`vim.pack`、`vim.lsp.config`、`vim.snippet`、blink.cmp v2 所需）
- `git`、`fzf`（fzf-lua 运行时需要）
- 可选：Nerd Font、Linux 的 `xclip` 或 `wl-clipboard`、`tmux`
- 语言 LSP 二进制（按需）：`gopls`、`lua-language-server`、`rust-analyzer`

```bash
# 示例：包管理器不可用时可手动放置 ~/.local/bin
brew install neovim git fzf lua-language-server   # macOS
go install golang.org/x/tools/gopls@latest         # Go
rustup component add rust-analyzer                 # Rust
```

插件安装到 `~/.local/share/nvim/site/pack/core/opt/`，无需手工复制；更新配置用 `:NvimConfUpdate`（`<leader>mcu`）或 `install.sh --update`；只更新插件用 `:packupdate`（`<leader>mdu`）。

### 可选：启用 blink.cmp 的 Rust fuzzy matcher

配置默认使用 `fuzzy = { implementation = 'prefer_rust' }`：已构建 Rust 原生库时使用 Rust，否则自动回退到 Lua，不影响补全功能。安装/更新脚本会在结束时检测原生库；缺失时会给出 `WARN` 和构建指引。需要 Rust 工具链（`cargo`）时可手动构建一次：

```bash
nvim --headless +'lua require("blink.cmp").build():wait()' +qa
```

构建产物位于插件目录，不进入本仓库；升级 `blink.cmp` 后如需要可重新构建。

## 文件结构

```
install.sh               # 一键安装 / 备份替换脚本（macOS / Linux）
init.lua                 # 入口，依次加载 6 个模块
lua/config/options.lua   # 基础选项、诊断浮窗、vim-visual-multi 键位
lua/config/plugins.lua   # vim.pack 插件清单（7 个仓库）
lua/config/ui.lua        # catppuccin / mini / blink.cmp / fzf-lua
lua/config/lsp.lua       # 官方 LSP 配置、inlay hint、CursorHold 诊断浮窗
lua/config/keymaps.lua   # leader 映射、fzf 入口、quickfix Esc、tmux 窗格导航
lua/config/update.lua    # :NvimConfUpdate 命令（调用 install.sh --update）
nvim-pack-lock.json      # 插件版本锁，首次启动自动安装
```

## 验证

```bash
nvim --headless +qa
```

- 退出码为 0
- `:checkhealth vim.lsp` 无 error
- 打开 `.go` / `.lua` / `.rs` 后 `:lua =vim.lsp.get_clients({bufnr=0})` 能看到对应 client
- 输入函数名出现补全菜单，`<CR>` / `<Tab>` 接受；接受后自动弹签名浮窗；诊断长消息在光标停留（`updatetime=300`）时以圆角浮窗显示
- 多光标（vim-visual-multi）：光标放到词上按 `<C-n>` 选中并追加下一个匹配，`<C-x>` 跳过当前匹配，`c` 修改全部选区，`Esc` 退出
- quickfix / location list 窗口按 `<Esc>` 关闭（也可 `:q`）

## 插件（7 个仓库，由 vim.pack + lock 管理）

- echasnovski/mini.nvim（basics / icons / notify / statusline / clue）
- catppuccin/nvim
- ibhagwan/fzf-lua
- Saghen/blink.cmp + Saghen/blink.lib
- neovim/nvim-lspconfig（仅作为 `lsp/*.lua` 配置仓库）
- mg979/vim-visual-multi（多光标；`options.lua` 中把 Skip Region 映射为 `<C-x>`，Find Under 为 `<C-n>`）

## 卸载

删除 `~/.config/nvim` 与 `~/.local/share/nvim/site/pack/core` 即可；用安装脚本安装的可执行文件位于 `~/.local/bin` 与 `~/.local/opt`（如有）。
