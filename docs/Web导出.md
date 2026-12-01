# COLORFORT Web 导出

用于 itch.io 浏览器版。工程使用 Godot 4.7.2 和 Compatibility 渲染器。先在 Godot 的导出模板管理器安装相同版本，单线程发布版需要 `web_nothreads_release.zip`。

## Godot 预设

通过「项目 → 导出」添加名称为 `Web` 的 Web 预设。使用官方默认模板，按以下选项导出发布版。

| 选项 | 值 |
| --- | --- |
| Export Mode | Export all resources |
| Filters to export non-resource files | `config/*.json` |
| Thread Support | 关闭 |
| Extensions Support | 关闭 |
| Canvas Resize Policy | Adaptive（`2`） |
| Focus Canvas on Start | 开启 |
| VRAM Texture Compression for Desktop / Mobile | 开启 / 关闭 |
| Progressive Web App | 关闭 |
| Custom HTML Shell / Head Include | 留空 |
| Export With Debug | 关闭 |

`config/*.json` 包括运行时通过文件接口读取的 `game_text.json` 和 `rogue_default.json`。Adaptive 让画布跟随网页的嵌入区。网页端音量和语言设置仍可在游戏内使用，页面负责尺寸和全屏。

在 Godot 编辑器导出为 `index.html`。也可在仓库根目录使用 PowerShell，需要先在工程中建立对应预设。

```powershell
New-Item -ItemType Directory -Force tmp/web | Out-Null
& '..\Godot_v4.7.2-stable_win64_console.exe' --headless --editor --import --path godot
& '..\Godot_v4.7.2-stable_win64_console.exe' --headless --path godot --export-release Web "$PWD/tmp/web/index.html"
```

把整个导出目录的**内容**打包成 ZIP。ZIP 根目录应直接包含 `index.html`、`index.js`、`index.wasm`、`index.pck` 和音频 Worklet 等同批生成的文件。

打包时将 [Noto Sans SC 许可证](../godot/resources/fonts/OFL-NotoSansSC.txt) 一并复制到 ZIP 根目录。字体作为资源进入 PCK，网页运行时直接使用，语言切换无需另外请求字体。 [Noto CJK 发布页](https://github.com/notofonts/noto-cjk/releases/tag/Sans2.004)

## itch.io 页面

选择 **HTML**，上传 ZIP，并把这个文件标记为 **This file will be played in the browser**。使用 **Embed in page** 时可填 **1408 × 840**，保留 **Click to Play** 并启用 **Fullscreen Button**。本预设关闭线程，可使用普通嵌入页面。发布前在 itch.io 预览里切换简体中文、点击开局，检查中文、键鼠、音效和 Esc。

[Godot Web 导出文档](https://docs.godotengine.org/en/latest/tutorials/export/exporting_for_web.html) · [itch.io HTML5 上传说明](https://itch.io/docs/creators/html5)
