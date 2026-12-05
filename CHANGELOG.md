# Changelog

改动一律记在「未发布」下面，分「新功能 / 改动 / 修复」三档，中英各一条，别写成小作文。
发版时把这一批挪到对应的版本号下面，然后清空「未发布」。

## 未发布 / Unreleased

### 中文

#### 新功能

- MIDI 导入后可在编辑器内实时调整声部、映射与键数，ghost 音符即时预览并一键应用到谱面。
- [移动] 制谱器支持手指编辑：长按音符拖动、长按已选音符 0.5 秒调整长条、空白处轻滑直接画出长条。

#### 改动

- 制谱器帮助面板改为自适应排版：字号随屏幕高度缩放，桌面行数多时自动分两列，小屏不再看不全。
- 制谱器右上角大分类页签支持用 G 键循环切换；G 不再兼任「重置播放速度」，速度需要回到 1.0 时拖播放速度滑条即可。

#### 修复

- 修复游戏内字体不跟随语言时，左下角歌曲信息的难度名显示成方块的问题（回退英文难度名）。
- 修复 KE 风格长条：裁剪条件收紧到该段被实际判定命中后才触发，消除长条在被判定前就整段消失、视觉与判定不符的问题。
- 修复制谱器按 F12 试玩后回到编辑器只剩伴奏、人声不响的问题：预览不再把人声音量压到 0，退出时也会把预览期间被标死的人声重新接回来。
- 修复 iOS 全新安装后点开图标瞬间闪退：首启进入资源拷贝界面时加载背景图，`Paths.image` 会退回内嵌资产，走 `Assets.getBitmapData → AssetLibrary.getImage → PNG::Decode`，在 hxcpp 上触发 `GCFree Zone mismatch` 断言（C++ 层 SIGTRAP，Haxe 的 try/catch 接不住，所以既没蓝屏也没日志）。拷贝界面改成纯色底，首启不再解码任何外部图片。

### English

#### Added

- MIDI imports now open a live panel in the chart editor: switch tracks, mapping and key count with instant ghost-note preview, then apply to the chart.
- [Mobile] Chart editor touch editing: long-press a note to drag it, hold a selected note to adjust its sustain, and swipe after placing a note to draw the sustain.

#### Changed

- The chart editor help panel now auto-fits the display — font size scales with the screen height and long lists switch to two columns, so it no longer overflows on small screens.
- Chart editor: G now cycles the right-hand category tabs; it no longer doubles as a playback-rate reset (drag the rate slider back to 1.0 instead).

#### Fixed

- Fixed the difficulty name in the bottom-left song info rendering as tofu when the in-game font does not follow the language; it now falls back to the English name.
- Fixed KE-style sustains: clipping now only fires once a hold segment is actually registered as hit, so the trail no longer vanishes before the judgement catches up.
- Fixed the chart editor losing its vocals after a F12 playtest: the preview no longer leaves the vocal tracks muted, and the editor re-arms them on return.
- Fixed the iOS build quitting instantly on a fresh install: the first launch opens the asset-copy screen, whose background image falls back to the embedded assets (`Assets.getBitmapData → AssetLibrary.getImage → PNG::Decode`) and trips hxcpp's `GCFree Zone mismatch` assertion — a C++ level SIGTRAP that Haxe's try/catch cannot see, hence no blue screen and no log. The copy screen now uses a flat colour and decodes no external image on first launch.

## 0.6.14 — 2026-12-02

### 中文

#### 新功能

- 全新的加载图与应用图标。
- 导入模组支持 7z / rar 并大幅提速。
- 制谱器加入 NPS / BPM / 小节 / Step 指示器。
- 判定弹窗可选放在 UI 上还是游戏场景内。
- 长条可选画在 strum 下面（Skin → Notes and Splashes，重载生效）。
- 新增 HUD 翻译开关。
- 数字滑块加入 - / + 精细调控。
- 资源包现在会检查更新；更新提示改为先看公告，底部「前往下载 / 跳过」，同一版本只烦一次。
- [iOS] ProMotion 机型自动 120 帧，应用可开启游戏模式。
- [安卓] 引入 ADPF 支持。

#### 改动

- 开发库升到 Lime 8.4.0 + OpenFL 9.6.0 正式版。
- 内嵌 event 与外置 event 恢复 psych 1.0.4 的共同读取。
- 判定计数器的 Total Notes Hit 改成显示「已命中 / 总数」，split coop 两边各算各的。
- Replay 改存原始难度名，跨语言打开不会认错，文件名也不会被吃成 `____`。
- 补齐三套语言缺的键（HUD 分数行、评级、难度名、ModFolder 标题、繁中按键页），按键页不再只剩英文。
- 更新检查把 `-RCn` 纳入比较，同一版号内 RC 数字大者更新。

#### 修复

- 修复移动版宽屏切换不是实时的问题。
- 修复内嵌与外置的相同事件（类型+时间点）会被触发两遍。
- 修复 darnell（erect）里 nene 和 ABot 音箱错位 200px —— 人和凳子现在一起挪。
- 修复 Nene 一进歌就抬刀、Fatal Finale 在 split coop 下误判死亡。
- 补了 60 多处漏掉的抗锯齿，顺手删掉三段永远不执行的空循环。
- 修复编辑器导入的一堆问题；`Save Events...` 不再把变体事件写进 base。
- 指定了材质的特殊 Note 不再叠加 Shader。

### English

#### New

- New loading art and a brand new app icon.
- Mod import supports 7z / rar and is much faster.
- Chart editor gained NPS / BPM / section / step indicators.
- Judgement popups can sit on the UI or inside the game scene.
- Sustains can be drawn behind the strums (Skin → Notes and Splashes, needs a reload).
- New HUD translation toggle.
- Number sliders gained - / + stepping.
- Content packs now check for updates; the toast opens an announcement first, with Download / Skip at the bottom, once per version.
- [iOS] ProMotion devices run at 120fps, and the app can enable Game Mode.
- [Android] Added ADPF support.

#### Changed

- Dev libraries moved to Lime 8.4.0 + OpenFL 9.6.0 stable.
- Embedded and external chart events are read together again (Psych 1.0.4 behavior).
- Judgement counter's Total Notes Hit now shows hit / total; split coop counts each side separately.
- Replays store the raw difficulty name, so cross-language loads no longer pick the wrong one and filenames stop collapsing into `____`.
- Filled in the missing keys for all three languages (score line, ratings, difficulty names, ModFolder titles, zh-TW keybind page).
- Update checks now take `-RCn` into account; a higher RC number wins within the same base version.

#### Fixed

- Fixed widescreen not applying in real time on mobile.
- Fixed identical events (type + time) firing twice when both embedded and external.
- Fixed nene and the ABot speaker being 200px apart in darnell (erect).
- Fixed Nene raising the knife on spawn and Fatal Finale false-killing in split coop.
- Added 60+ missing antialiasing setups and removed three loops that never ran.
- Fixed a pile of editor import issues; `Save Events...` no longer writes variant events into base.
- Notes with a custom material no longer get the shader applied.
