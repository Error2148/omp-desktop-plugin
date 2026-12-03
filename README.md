# omp-desktop-plugin

把 Tern + omp 配成 Codex / Claude 桌面风格：按项目组织的对话布局、思考链与工具调用展示、常用偏好。支持 Windows 和 macOS，一行命令安装。

## 包含内容

| 部分 | 效果 |
|---|---|
| Tern 插件 `omp-desk` | 每个 Tern 会话是一个项目，首个标签是「项目主页」：进行中的对话、该项目的 omp 历史（点击继续）、其他项目；新对话在项目目录打开；没有项目目录的默认会话里，每个新对话各用 `~/omp-default/<时间>` 下的一个空目录，互不污染上下文；文件拖进 omp 对话框直接粘贴路径 |
| Tern 偏好 | 竖排标签、新标签默认开 Agent、跟随系统主题、选中即复制、回合结束通知、8x 抗锯齿、宽版对话区、光标平滑闪烁、响铃波纹、笔记本打开即启动；Windows / Linux 下 Ctrl+C 有选中时复制、无选中时发送 ^C |
| omp 显示 | 思考块显示且默认折叠、思考摘要不含代码块、工具调用折叠成一行（`compact-tools` 扩展）、状态栏思考等级图标、会话标题带图标 |
| omp 工具 | 开启 `computer`（操作桌面窗口）和 `generate_image`（生成图片）；不读取项目里的 `AGENTS.md` / `CLAUDE.md` |
| omp 快捷键 | `Ctrl+Shift+O` / `Alt+T` 切换工具调用显示 |
| 模型（可选） | 默认不动你的模型配置；加 `--models` 才装作者的那一套，见下文 |

## 前置条件

- 已安装 Tern（自带 omp），并至少启动过一次
- 在 Tern 的终端或 omp 对话里执行安装命令：那里 `omp` 和 `tern` 两个命令都可用

## 安装

一行命令，Windows / macOS / Linux 相同：

```sh
omp sh -c "curl -fsSL https://raw.githubusercontent.com/Error2148/omp-desktop-plugin/main/install.sh | omp sh"
```

装完完全退出再重新打开 Tern。以后更新也是再执行这一行，没变化的部分不会动。

### 让 AI 安装

把这句话发给能执行命令的 AI 助手（omp、Claude Code、Codex 等）：

```text
运行 omp sh -c "curl -fsSL https://raw.githubusercontent.com/Error2148/omp-desktop-plugin/main/install.sh | omp sh" ，把脚本最后的「安装摘要」原样告诉我；失败就把完整输出发给我，不要手动改任何配置文件。
```

### 从克隆安装

```sh
git clone https://github.com/Error2148/omp-desktop-plugin.git
cd omp-desktop-plugin
omp sh install.sh
```

Windows 也可以运行 `powershell -ExecutionPolicy Bypass -File install.ps1`。

### 可选：作者的模型配置

```sh
omp sh -c "curl -fsSL https://raw.githubusercontent.com/Error2148/omp-desktop-plugin/main/install.sh | omp sh -s -- --models"
```

克隆安装时是 `omp sh install.sh --models`。内容见 `omp/models.txt`：默认模型 `anthropic/claude-fable-5-2`（思考强度 xhigh），子代理全部用 `openai-codex/gpt-6.2-sol`，子代理强度由主模型指定、最高 high，`task` 子代理用 priority 服务等级。需要已在 omp 中登录 Anthropic 和 OpenAI Codex（`omp login`），否则对应的模型不可用。

## 平台差异

| | Windows | macOS | Linux |
|---|---|---|---|
| 添加项目时选文件夹 | 系统选文件夹窗口 | 访达选择窗口 | 手动输入路径 |
| Ctrl+C 智能复制 | 绑定 | 不绑定（⌘C 本来就是复制） | 绑定 |
| 验证情况 | 已实测 | 未经真机验证 | 未经真机验证 |

macOS 和 Linux 的部分是按 Tern 文档写的，没有在真机上跑过。装完有问题时，请带上 `tern plugin list` 的输出和安装脚本的「安装摘要」提 issue。

## 安装脚本会改什么

- omp：按 `omp/settings.txt` 逐项 `omp config set`，其他配置不动；列表类设置（如 `disabledExtensions`）只追加缺少的项；当前 omp 版本不认识的项会跳过，并列在安装摘要的警告里
- omp 扩展复制到 `~/.omp/agent/extensions/`，内容不同时原文件先备份为 `.bak`
- omp 快捷键按动作合并，已有的不覆盖
- Tern 插件装到 Tern 配置目录下的 `plugins/omp-desk`（`tern plugin dir` 可以看到位置）
- Tern `settings.json` 按键合并，同名键以本仓库为准（macOS 上不合并 Ctrl+C 绑定）
- 只有内容确实被替换时，才把原插件和原 `settings.json` 备份到 Tern 配置目录下的 `backup-omp-desk-<时间>`

## 修改配置

增删 omp 配置只改 `omp/settings.txt`，每行一个 `键 值`，`键[] 值` 表示往列表设置里追加一项；模型相关的放 `omp/models.txt`。
