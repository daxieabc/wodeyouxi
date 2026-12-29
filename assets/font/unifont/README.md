# 游戏像素字体：GNU Unifont

游戏界面统一使用 **GNU Unifont 18.0.01**，包括中文、拉丁字母、数字和富文本各字重。原始字体未做子集化、改名或轮廓修改。

- 官方项目及下载说明：https://unifoundry.com/unifont/
- 原始文件：https://unifoundry.com/pub/unifont/unifont-18.0.01/font-builds/unifont-18.0.01.otf
- 下载日期：2026-09-20。
- 使用字体的SIL Open Font License 1.1许可，完整条款保存在`OFL-1.1.txt`；上游双许可说明保存在`LICENSE.txt`，原始作者／版权信息保留在字体元数据中。

统一入口为 `../game_font.tres` 和 `scenes/ui/pixel_style.gd`。正文使用原生 16px 点阵；标题使用 32/48/64px 整数倍。关闭抗锯齿、系统字体回退和子像素定位，保留最近邻过滤。小字号不加描边或阴影，避免中文笔画粘连。

自动适配依据完整行框、换行与行距计算高度。长说明优先扩展布局或滚动，不能缩到 16px 以下；同组祝福说明固定 16px。`tools/tests/ui_readability_audit.gd` 沿正式流程检查可见行数、统一字体、文本尺寸，并补充房间和事件组件覆盖。验证使用隔离 APPDATA 和 `--audio-driver Dummy`。
