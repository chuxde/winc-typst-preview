# Winc Typst Preview

在 Winc 同一窗口中预览 Typst 文档。点击标签栏预览按钮或按 `Ctrl+Alt+P`，即可查看当前编辑内容的 PDF 排版效果。

## 快速开始

1. 安装 Winc 0.3.601 或更高版本，并确保终端能运行 `typst --version`。
2. 从 [Releases](https://github.com/chuxde/winc-typst-preview/releases) 下载安装包，在 Winc 的「设置 → 插件 → 添加插件」中安装 ZIP。
3. 打开 [demo.typ](examples/demo.typ)，点击预览按钮。

可在插件设置中开启「保存时自动编译」。配合 Winc 自动保存使用时，刷新频率取决于保存间隔和 PDF 重载行为。详见[使用说明](typst-preview/README.md)。

## 本地开发

在 Winc 中将 `typst-preview` 目录加载为开发插件。修改后在仓库根目录运行以下命令检查并打包。

```sh
winc plugin check typst-preview
winc plugin pack typst-preview
```
