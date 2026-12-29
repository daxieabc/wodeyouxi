# 动物远征队

这是可直接在 Godot 4.7.2 标准版中编辑的项目，使用 GL Compatibility 渲染器。游戏从主菜单开始，选择领队与阵容后进入远征地图。

## 换电脑开发

1. 克隆仓库或下载并解压整个源码包。保留 .import、.uid、.res 以及各资源的相对路径。
2. 安装 Godot 4.7.2。在 Windows 上可将 godot.exe 或 godot4.exe 加入 PATH，也可将环境变量 GODOT_BIN 设为编辑器程序的完整路径。
3. 首次打开前，在项目根目录用 PowerShell 执行下面的命令。它会静音导入字体与其余资源，完成后自动退出。

~~~powershell
.\启动.cmd --import-only
~~~

4. 用 Godot 项目管理器导入根目录下的 [project.godot](project.godot)，按 F5 从主菜单运行。双击启动.cmd 也可直接启动游戏。

其他系统可以在 Godot 中直接导入项目。空缓存首次导入时，编辑器可能先报告主题字体尚未生成。等资源导入完成后，关闭并重新打开项目即可。

## 源码与存档

- Git 保留场景、脚本、着色器、配置、正式素材、授权文件和开发测试工具。Godot 在本机生成 .godot 缓存，无需提交。测试截图、安装包、发布模板和个人设置也无需上传。
- Windows 的存档和音量设置默认位于 %APPDATA%\AnimalExpeditionPixel。仓库不包含个人存档。
- 运行和编辑游戏不需要导出模板。制作 Windows 发行包时，另行安装匹配版本的官方 x64 模板，可运行 python tools/release/build_windows.py，也可通过 --editor 和 --template 指定路径。
- 源码许可见 [LICENSE](LICENSE)。字体授权见 [assets/font](assets/font)，音效来源见 [CREDITS.md](assets/sfx/CREDITS.md) 和 [动物录音说明](assets/sfx/animal_recordings_v2/CREDITS.txt)。特效来源见 [素材说明](assets/effects/animal_combat/NOTICE.md) 和 [Pixelfx 授权](assets/effects/pixelfx_adapted/LICENSE)。
