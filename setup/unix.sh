#!/bin/sh
# SETUP FOR MAC AND LINUX SYSTEMS!!!
# REMINDER THAT YOU NEED HAXE INSTALLED PRIOR TO USING THIS
# https://haxe.org/download
cd ..
# CI 里 workflow 已把 haxelib 钉到项目内 .haxelib/（HAXELIB_REPO 注入），这里别再 setup 到
# ~/haxelib 把配置覆盖掉，否则依赖落到家目录、缓存里的 .haxelib/ 是空的。
# 本地开发不设该变量，行为完全不变。
if [ -z "$HAXELIB_REPO" ]; then
  echo Makking the main haxelib and setuping folder in same time..
  mkdir ~/haxelib && haxelib setup ~/haxelib
fi
echo Installing dependencies...
echo This might take a few moments depending on your internet speed.
haxelib install flixel 6.2.0 --skip-dependencies
haxelib install flixel-addons 4.0.1 --skip-dependencies
haxelib install flixel-tools 1.5.1 --skip-dependencies
haxelib install hscript-iris 1.1.3 --skip-dependencies
haxelib install tjson 1.4.0 --skip-dependencies
haxelib install hxdiscord_rpc 1.2.4 --skip-dependencies
haxelib git hxvlc https://github.com/IceTheAxe/hxvlc --skip-dependencies
haxelib install extension-androidtools 2.2.2 --skip-dependencies
haxelib git moonchart https://github.com/MaybeMaru/moonchart.git --skip-dependencies
haxelib git extension-document-picker https://github.com/TieGao/extension-document-picker fe-patches --skip-dependencies
# lime 钉到 self-built 提交，**不要改回浮动分支**。
# 历史：2026-11-29 的 self-built（2044f289f）在 PNG.cpp 加了
#   System::GCEnterBlocking() / GCExitBlocking()
# 内部走 hxcpp 的 gc_enter_blocking() → hx::EnterGCFreeZone()（不进检查）；外层
# AutoGCFreeZone 已占着时内层再 Enter/Exit 一对会关掉外层状态，外层析构再 Exit 命中
#   CriticalGCError("GCFree Zone mismatch") → SIGTRAP
# 表现为 iOS 全新安装点开即闪退（CopyState 加载第一张内嵌 PNG 时崩）。
# 2026-12-07 上游 5c7bb043 已改成 gc_try_blocking() + gcBlockingEntered 守卫，
# 2026-12-08 的 self-built 4cdf8588（CI run 47950041754，ios/macos 全绿）带上了修复，
# 同时含 AudioBuffer.duration（fork funkin.vis 的 StreamPcmWindow 需要），故解钉到此版。
haxelib git lime https://github.com/IceTheAxe/lime 4cdf8588667e5eb0bbdf4fd1986756ec99c73bc2 --always
haxelib git openfl https://github.com/TieGao/openfl --skip-dependencies --always
haxelib install format --skip-dependencies --always
haxelib install hxp --skip-dependencies --always
# 运行时用 libhxcpp（openfl 接续维护的 hxcpp，170+ 修复），不再拉 TieGao/hxcpp。
# 装完跑一次 `libhxcpp setup`：它用 haxelib dev 把 `hxcpp` 这个名字重定向过去，
# 所有 -lib hxcpp 的库（lime / flxanimate / hxvlc …）自动拿到同一份运行时。
# setup 只作用于本次构建的项目内 .haxelib，不碰全局；要回退是 `haxelib run libhxcpp off`。
# 6.1.0 还没发到 lib.haxe.org（最高 6.0.4），走 git 并钉 commit；
# git 版不带预编译的 build tool，要现场编一次 hxcpp.n（release 版才自带）。
haxelib git libhxcpp https://github.com/openfl/libhxcpp ff4d17f3a301a17e1baf76e7f8e1977616d7ebc6 --skip-dependencies
LIBHXCPP_DIR=$(haxelib libpath libhxcpp 2>/dev/null | grep -m1 -E '^([A-Za-z]:[/\\]|/)' | tr -d '\r' || true)
if [ -n "$LIBHXCPP_DIR" ] && [ ! -f "$LIBHXCPP_DIR/hxcpp.n" ]; then
	( cd "$LIBHXCPP_DIR/tools/hxcpp" && haxe compile.hxml ) || echo "[setup] libhxcpp build tool 编译失败"
fi
haxelib git flxanimate https://github.com/Dot-Stuff/flxanimate 0188d47c982913eb10fad7bd75f062ddfc680f4b --always
haxelib git linc_luajit https://github.com/TieGao/linc_luajit_largs 0f102b33106e1f6c0199e8983e0f471ab78aa6ad --always
haxelib git luahscript https://github.com/VapireMox/luahscript 122acb150ba5a55d02b138c2530fa5619fb06c3a --always
haxelib git funkin.vis https://github.com/IceTheAxe/funkVis 9137ac29ab3da195a575207c99f0065986b939e9 --always
haxelib git grig.audio https://gitlab.com/haxe-grig/grig.audio.git cbf91e2180fd2e374924fe74844086aab7891666 --always
# 放最后：写的是 haxelib repo 的 .dev 重定向，必须在 haxelib 本身可用之后
haxelib run libhxcpp setup
echo Finished!
