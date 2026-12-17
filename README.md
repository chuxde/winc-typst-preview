# Winc Typst Preview

在 Winc 同一窗口中预览 Typst 文档。点击标签栏的眼睛图标，选择「打开」或「更新」。也可按 `Ctrl+Alt+P` 打开 PDF，按 `Ctrl+Alt+U` 更新文件并保留当前分栏。

## 快速开始

1. 安装 Winc 0.3.601 或更高版本，并确保终端能运行 `typst --version`。
2. 在 Winc 的「设置 → 插件 → 添加插件」里选择从 Git 仓库安装，填入 `https://github.com/chuxde/winc-typst-preview.git`。
3. 打开 [demo.typ](examples/demo.typ)，点击预览按钮并选择「打开」。右键 PDF 标签可将它移到右侧新窗格。

可在插件设置中开启「保存时自动编译」。配合 Winc 自动保存使用时，刷新频率取决于保存间隔和 PDF 重载行为。详见[使用说明](typst-preview/README.md)。

## 更新插件

从 Git 安装后，在 Winc 插件设置中检查更新。Winc 跟踪默认分支的 typst-preview 目录。若之前使用 ZIP 安装，请改用 Git 地址安装。访问私有仓库需要本机 Git 已获得读取权限，地址中不要填写令牌。

## 本地开发

在 Winc 中将 `typst-preview` 目录加载为开发插件。修改后在仓库根目录运行以下命令检查并打包。

```sh
winc plugin check typst-preview
winc plugin pack typst-preview
```
