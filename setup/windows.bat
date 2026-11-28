@echo off
color 0a
cd ..
@echo on
echo Installing dependencies...
echo This might take a few moments depending on your internet speed.
REM 每行都带 || exit /b 1：haxelib 装挂了必须立刻停。半装的库（典型是 luahscript
REM 只剩一个空目录）在后面的编译里表现为 Type not found，CI 还会把这份坏状态存进
REM 缓存、之后每轮都命中它。对齐主版 windows.bat，多了 extension-androidtools /
REM extension-document-picker 两个移动端库；flxanimate / linc_luajit 必须带
REM --skip-dependencies，否则它们的依赖解析会把 release 版 hxcpp 4.3.2 拽下来
REM 覆盖 git 版，装一半 std@sys_file_type 崩掉（2026-11-04 CI 实录）。
haxelib git flixel https://github.com/TieGao/flixel --skip-dependencies || exit /b 1
haxelib git flixel-addons https://github.com/TieGao/flixel-addons --skip-dependencies || exit /b 1
haxelib install flixel-tools 1.5.1 --skip-dependencies || exit /b 1
REM hscript-iris-nmv = NMV 方言 fork（pisayesiwsi/hscript-iris @ 62d828b，未发布到 haxelib），
REM 官方 1.1.3 解析不了脚本层的 EFor/CString 自定义语法节点，只能 git 别名安装。
REM 这两行只属于 NMV-Features 分支（main 的 Project.xml 用官方 hscript-iris），勿并回 main。
haxelib git hscript-iris-nmv https://github.com/pisayesiwsi/hscript-iris 62d828b --skip-dependencies --always || exit /b 1
rem tjson 已 vendor 进 source/tjson/（BSD，原库停更），不再走 haxelib（2026-11-13 对齐主版）
haxelib install hxdiscord_rpc 1.2.4 --skip-dependencies || exit /b 1
haxelib git hxvlc https://github.com/IceTheAxe/hxvlc --skip-dependencies --always || exit /b 1
haxelib install extension-androidtools 2.2.2 --skip-dependencies || exit /b 1
haxelib git extension-document-picker https://github.com/TieGao/extension-document-picker fe-patches --skip-dependencies || exit /b 1
haxelib git lime https://github.com/IceTheAxe/lime haxelib --always || exit /b 1
haxelib git openfl https://github.com/TieGao/openfl --skip-dependencies --always || exit /b 1
haxelib git moonchart https://github.com/MaybeMaru/moonchart.git --skip-dependencies || exit /b 1
haxelib install format --skip-dependencies || exit /b 1
haxelib install hxp --skip-dependencies || exit /b 1
haxelib git hxcpp https://github.com/TieGao/hxcpp.git || exit /b 1
haxelib git flxanimate https://github.com/Dot-Stuff/flxanimate 0188d47c982913eb10fad7bd75f062ddfc680f4b --always --skip-dependencies || exit /b 1
haxelib git linc_luajit https://github.com/TieGao/linc_luajit_largs 82388eb8d9eb084d91da6ff63de44426c4df0a6e --always --skip-dependencies || exit /b 1
haxelib git luahscript https://github.com/VapireMox/luahscript 122acb150ba5a55d02b138c2530fa5619fb06c3a --always || exit /b 1
haxelib git funkin.vis https://github.com/FunkinCrew/funkVis 22b1ce089dd924f15cdc4632397ef3504d464e90 --always || exit /b 1
haxelib git grig.audio https://gitlab.com/haxe-grig/grig.audio.git cbf91e2180fd2e374924fe74844086aab7891666 --always || exit /b 1
haxelib set hxcpp git || exit /b 1
REM NMV blend 语义需要 flxanimate 库补丁（blendNoBake + 绘制树实时混合 + 遮罩贴回混合，
REM 见 setup\flxanimate-nmv-blend.patch）。Dot-Stuff 上游没有 blendNoBake，该改动此前只
REM 存在于本地 E 仓检出的未提交状态，CI 干净检出编译必炸（PsychFlxAnimate.hx blendNoBake，
REM 11-22 / 11-28 实录）。
REM 定位一律用 %~dp0（脚本自身目录）反推仓库根 —— 上面有 cd ..，相对路径（source\nmv、
REM ..\..\..\setup\）挪一步就全失效；旧版还多一道 %HAXELIB_REPO% 门控，那个变量只有
REM cache-build.yml 注入。库路径也不能只看 %USERPROFILE%\haxelib：GitHub runner 的
REM haxelib 装在 Haxe 工具链目录下（C:\hostedtoolcache\windows\haxe\<ver>\x64\lib），
REM 唯一可靠来源是 `haxelib config`。
REM 出错一律走顶层 exit /b 1（goto 跳出来），别在嵌套 ( ) 块里 exit —— 那里返回码会丢。
set "FNF_SETUP_DIR=%~dp0"
if not exist "%FNF_SETUP_DIR%..\source\nmv" goto :fnf_nmv_patch_done
set "FNF_LIB=%HAXELIB_REPO%"
if defined FNF_LIB goto :fnf_nmv_patch_ready
for /f "usebackq delims=" %%i in (`haxelib config 2^>nul`) do if not defined FNF_LIB set "FNF_LIB=%%i"
if not defined FNF_LIB set "FNF_LIB=%USERPROFILE%\haxelib"
:fnf_nmv_patch_ready
if not exist "%FNF_LIB%\flxanimate\git" (
  echo [ERROR] flxanimate nmv-blend patch: 在 %FNF_LIB% 下找不到 flxanimate 的 git 检出
  exit /b 1
)
pushd "%FNF_LIB%\flxanimate\git"
git apply --reverse --check "%FNF_SETUP_DIR%flxanimate-nmv-blend.patch" >nul 2>&1
if not errorlevel 1 (
  echo flxanimate nmv-blend patch: already applied
  goto :fnf_nmv_patch_pop
)
git apply --ignore-whitespace "%FNF_SETUP_DIR%flxanimate-nmv-blend.patch"
if errorlevel 1 (
  echo [ERROR] flxanimate nmv-blend patch: 应用失败，多半是 flxanimate 版本漂移，需按新 commit 重做补丁
  popd
  exit /b 1
)
echo flxanimate nmv-blend patch: applied
:fnf_nmv_patch_pop
popd
:fnf_nmv_patch_done
echo Finished!
pause
