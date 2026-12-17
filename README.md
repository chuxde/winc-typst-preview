# Winc Typst Preview

在 Winc 同一窗口中预览 Typst 文档。点击标签栏的眼睛图标，直接编译当前编辑内容并打开 PDF，无需再确认。

## 快速开始

1. 安装 Winc 0.3.601 或更高版本，并确保终端能运行 `typst --version`。
2. 在 Winc 的「设置 → 插件 → 添加插件」里选择从 Git 仓库安装，填入 `https://github.com/chuxde/winc-typst-preview.git`。
3. 打开 [demo.typ](examples/demo.typ)，点击眼睛图标或按 `Ctrl+Alt+P`。
4. PDF 打开后，点击其标签栏右端的分栏图标，将预览移到右侧新窗格。左侧可继续编辑源码。

分栏后按 `Ctrl+Alt+U` 手动更新 PDF。固定分栏写作时，可在插件设置中开启「固定分栏时仅更新 PDF」，此时眼睛图标只更新文件，不打开新标签。首次打开或关闭后使用 `Ctrl+Alt+P`。

可在插件设置中开启「保存时自动编译」。配合 Winc 自动保存使用时，刷新频率取决于保存间隔和 PDF 重载行为。详见[使用说明](typst-preview/README.md)。

## 代码/标记模式切换

在本地 `.typ` 文件中，点击标签栏的 `{#}` 图标或按快捷键（Windows: `Ctrl+Alt+M`，macOS: `⌘+⌥+M`），可将当前文档在 **标记模式（Markup）** 与 **代码模式（Code，顶层 `#{ ... }`）** 之间互相转换；选中片段后也可右键选择 **Typst 切换选区代码/标记模式**。

- **标记 → 代码**：将顶层独立 `#set`、`#let`、`#show`、`#import`、`#include`、控制流及函数调用语句去掉 `#` 并放入 `#{ ... }`；连续的正文、标题、列表、公式块、raw 代码块和行内 `#var` 统一包裹进 `[...]` 内容块，避免混写语法错误。
- **代码 → 标记**：拆掉外层 `#{ ... }`，将顶层代码语句还原为 `#...`（普通表达式包为 `#(...)`），顶层 `[...]` 内容块还原为普通标记文本。

## 智能粘贴（macOS 和 Windows）

先将本地文档保存为 .typ。复制图片或表格后，在源码正文空行右键选择 **Typst 智能粘贴图片或表格**。有选区时也能打开此菜单，内容插入光标处。默认保留普通粘贴。

| 平台 | 智能粘贴快捷键 | 本地工具 |
| --- | --- | --- |
| macOS | ⌘ + ⌥ + V | 系统自带 osascript 和 AppKit |
| Windows | Ctrl + Alt + V | Windows PowerShell |

在 macOS 上，打开 Winc 设置 → 插件 → Typst 预览，开启 **macOS 使用 ⌘V 智能粘贴** 后，本地 .typ 编辑区的 ⌘V 会尝试转换图片和表格，普通文本直接插入。此选项默认关闭。开启后每次 ⌘V 都会启动系统脚本，内容插在主光标处，不能代替原生的选区覆盖和多光标粘贴。需要时关闭选项恢复原生行为。

- 截图或单张 PNG、JPEG、BMP 文件（macOS 还支持 TIFF）会保存为文档旁 assets 目录下的独立 PNG，插入 `#image("assets/…png", width: 100%)`。撤销插入不会删除图片文件。
- 从 Excel、Numbers 等复制带制表符的矩形数据，插入可编辑的 `#table(...)`。表格和位图同时存在时优先使用表格。若剪贴板提供标准 HTML 表格，支持将 rowspan、colspan 转为 Typst 的 table.cell。仅有制表符文本或截图时无法还原合并关系。不会还原字体、颜色或电子表格公式。最多 100 列、10000 个单元格。
- 需要允许插件调用所在平台的粘贴脚本。macOS 首次使用时可能会询问粘贴权限。仅在触发智能粘贴时读取剪贴板，在本机处理，不更改剪贴板。若系统策略禁止脚本，智能粘贴不可用。

## 更新插件

从 Git 安装后，在 Winc 插件设置中检查更新。Winc 跟踪默认分支的 typst-preview 目录。若之前使用 ZIP 安装，请改用 Git 地址安装。

## 本地开发

在 Winc 中将 `typst-preview` 目录加载为开发插件。Windows 下在仓库根目录运行以下命令检查并打包。macOS 的剪贴板测试由 GitHub Actions 在独立剪贴板上运行。

```sh
winc plugin check typst-preview
powershell.exe -NoProfile -STA -File tests/paste.ps1
powershell.exe -NoProfile -File build.ps1
```
