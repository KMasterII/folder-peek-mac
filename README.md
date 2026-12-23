# 文件夹预览 · Folder Peek

在 Finder 里选中文件夹并按空格，直接查看目录结构和文件预览。

**[下载 v0.6.0 · Apple 芯片版](https://github.com/KMasterII/folder-peek-mac/releases/download/v0.6.0/Folder-Peek-0.6.0-macOS-arm64.zip)**　·　[版本说明与 SHA-256 校验文件](https://github.com/KMasterII/folder-peek-mac/releases/latest)

适用于 Apple 芯片 Mac，macOS 14 或更高版本。使用本地临时签名，未经 Apple Developer ID 签名和公证。macOS 可能会拦截首次打开，亦可从源码构建。

下载后解压，将 `文件夹预览.app` 拖入「应用程序」。如需校验，请把压缩包和同版本的 `SHA256SUMS.txt` 放在同一目录，运行 `shasum -a 256 -c SHA256SUMS.txt`。

## 使用

1. 将应用放进「应用程序」并启动。它常驻菜单栏，不显示主窗口。
2. 在系统设置中确认已启用对应的「快速查看」扩展。若已有同类文件夹预览扩展，建议一次只启用一个。
3. 在 Finder 中选中文件夹并按空格。用方向键浏览内容，空格或 Esc 关闭。

## 隐私和权限

预览按需读取当前文件夹及展开的子目录。键盘桥接仅在预览可见期间处理方向键，可能需要相关系统权限。应用不提供云端上传服务。此项目包含菜单栏宿主和 Quick Look 扩展，未公证的扩展可能受系统策略限制。

## 从源码构建

需要安装 Xcode 及对应的 macOS SDK。在项目根目录执行以下命令。

```sh
bash script/test_core.sh
bash script/test_spreadsheet.sh
bash script/build.sh
```

完成后可在 `dist/文件夹预览.app` 找到应用。
