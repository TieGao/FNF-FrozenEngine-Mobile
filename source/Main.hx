package;

import debug.FPSCounter;
import backend.Highscore;
import flixel.FlxGame;
import openfl.Lib;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.display.StageScaleMode;
import lime.app.Application;
import states.TitleState;
#if HSCRIPT_ALLOWED
import crowplexus.iris.Iris;
import psychlua.HScript.HScriptInfos;
#end
import mobile.backend.MobileScaleMode;
import openfl.events.KeyboardEvent;
import lime.system.System as LimeSystem;

#if (linux || mac)
import lime.graphics.Image;
#end
#if COPYSTATE_ALLOWED
import states.CopyState;
#end

#if desktop
import backend.ALSoftConfig;
#end

#if CRASH_HANDLER
import backend.BlueScreenCrashHandler;
#end
import backend.Highscore;

// NATIVE API STUFF, YOU CAN IGNORE THIS AND SCROLL //
#if (linux && !debug)
@:cppInclude('./external/gamemode_client.h')
@:cppFileCode('#define GAMEMODE_AUTO')
#end

class Main extends Sprite
{
	public static final game = {
		width: 1280, // WINDOW width
		height: 720, // WINDOW height
		initialState: TitleState, // initial game state
		zoom: -1.0, // 添加 zoom 字段用于自动缩放计算
		framerate: 60, // default framerate
		skipSplash: true, // if the default flixel splash screen should be skipped
		startFullscreen: false // if the game should start at fullscreen mode
	};

	public static var fpsVar:FPSCounter;

	public static final platform:String = #if mobile "Phones" #else "PCs" #end;

	public static function main():Void
	{
		Lib.current.addChild(new Main());
		#if cpp
		cpp.NativeGc.enable(true);
		#elseif hl
		hl.Gc.enable(true);
		#end
	}

	public function new()
	{
		super();
		
		#if mobile
		#if android
		StorageUtil.requestPermissions();
		#end
		StorageUtil.ensureDataRoot();
		Sys.setCwd(StorageUtil.getStorageDirectory());
		#end
		// 只留原生（hxcpp）critical error 处理；Haxe 层未捕获异常统一交给
		// backend.BlueScreenCrashHandler（在 setupGame 里 install，与主版一致）
		backend.CrashHandler.initNative();

		#if (cpp && windows)
		backend.Native.fixScaling();
		#end

		// 延迟初始化，确保 stage 已准备好
		if (stage != null)
		{
			init();
		}
		else
		{
			addEventListener(Event.ADDED_TO_STAGE, init);
		}
	}

	private function init(?E:Event):Void
	{
		if (hasEventListener(Event.ADDED_TO_STAGE))
		{
			removeEventListener(Event.ADDED_TO_STAGE, init);
		}

		setupGame();
	}

	private function setupGame():Void
	{
		// 尽早接管 trace，加载阶段的日志也能进屏幕缓冲（显示开关见 Advanced → Show Console Log）
		debug.ScreenLog.install();

		// 从 1.0.1 保留的自动缩放计算
		var stageWidth:Int = Lib.current.stage.stageWidth;
		var stageHeight:Int = Lib.current.stage.stageHeight;

		// 加载保存的数据
		FlxG.save.bind('funkin', CoolUtil.getSavePath());

		var renderResIdx:Int = 0;
		var wideScreen:Bool = false;

		if (FlxG.save.data != null)
		{
			if (Reflect.hasField(FlxG.save.data, 'wideScreen'))
				wideScreen = cast FlxG.save.data.wideScreen;
			if (Reflect.hasField(FlxG.save.data, 'renderResolution'))
				renderResIdx = getRenderResolutionIndex(FlxG.save.data.renderResolution, wideScreen);
		}

		// 根据宽屏模式设置游戏舞台尺寸（与主版一致：宽屏 = 1680x720 / 21:9 逻辑画布）
		game.width = wideScreen ? Math.round(720 * 21.0 / 9.0) : 1280;
		game.height = 720;

		if (game.zoom == -1.0)
		{
			var ratioX:Float = stageWidth / game.width;
			var ratioY:Float = stageHeight / game.height;
			game.zoom = Math.min(ratioX, ratioY);

			#if mobile
			// 移动端没有物理窗口可 resize，只能让画布比例跟着屏幕走：
			// 宽屏开 → 画布 = 屏幕比例，MobileScaleMode 等比铺满；
			// 宽屏关 → 保持 1280x720，交给 MobileScaleMode 居中留 16:9 黑边。
			// 尺寸算法必须和运行中切换共用 mobileCanvasSize()，否则开关前后画布不是同一套。
			var canvas = mobileCanvasSize(stageWidth, stageHeight, wideScreen);
			game.width = canvas.w;
			game.height = canvas.h;
			#end
			// 桌面端不要反推画布（此前 #else 分支就是这么写的）：FlxG.initialWidth/Height 会被改成
			// 屏幕比例（1280x720 窗口 → 1680x945，16:9），而 applyRenderResolution 又把窗口拉成
			// 1680x720（21:9），RatioScaleMode 只能把 16:9 画布缩进 21:9 窗口 → 两侧各 200px 大黑边。
			// 主版宽屏是「窗口 + 画布都 21:9」，所以桌面端这里必须原样保留 1680x720。
		}

		// 从 1.0.4 保留的初始化代码（但移到 setupGame 中）
		#if VIDEOS_ALLOWED
		hxvlc.util.Handle.init(#if (hxvlc >= "1.8.0")  ['--no-lua'] #end);
		#end

		#if LUA_ALLOWED
		Mods.pushGlobalMods();
		#end
		Mods.loadTopMod();

		// 首次启动时把 content/CustomCharts 建出来，用户可直接往里放谱面。
		#if sys
		Paths.ensureContentDirs();
		Paths.logAssetEnvironment();
		#end

		Highscore.load();


		#if HSCRIPT_ALLOWED
		Iris.warn = function(x, ?pos:haxe.PosInfos) {
			Iris.logLevel(WARN, x, pos);
			var newPos:HScriptInfos = cast pos;
			if (newPos.showLine == null) newPos.showLine = true;
			var msgInfo:String = (newPos.funcName != null ? '(${newPos.funcName}) - ' : '')  + '${newPos.fileName}:';
			#if LUA_ALLOWED
			if (newPos.isLua == true) {
				msgInfo += 'HScript:';
				newPos.showLine = false;
			}
			#end
			if (newPos.showLine == true) {
				msgInfo += '${newPos.lineNumber}:';
			}
			msgInfo += ' $x';
			if (PlayState.instance != null)
				PlayState.instance.addTextToDebug('WARNING: $msgInfo', FlxColor.YELLOW);
		}
		Iris.error = function(x, ?pos:haxe.PosInfos) {
			Iris.logLevel(ERROR, x, pos);
			var newPos:HScriptInfos = cast pos;
			if (newPos.showLine == null) newPos.showLine = true;
			var msgInfo:String = (newPos.funcName != null ? '(${newPos.funcName}) - ' : '')  + '${newPos.fileName}:';
			#if LUA_ALLOWED
			if (newPos.isLua == true) {
				msgInfo += 'HScript:';
				newPos.showLine = false;
			}
			#end
			if (newPos.showLine == true) {
				msgInfo += '${newPos.lineNumber}:';
			}
			msgInfo += ' $x';
			if (PlayState.instance != null)
				PlayState.instance.addTextToDebug('ERROR: $msgInfo', FlxColor.RED);
		}
		Iris.fatal = function(x, ?pos:haxe.PosInfos) {
			Iris.logLevel(FATAL, x, pos);
			var newPos:HScriptInfos = cast pos;
			if (newPos.showLine == null) newPos.showLine = true;
			var msgInfo:String = (newPos.funcName != null ? '(${newPos.funcName}) - ' : '')  + '${newPos.fileName}:';
			#if LUA_ALLOWED
			if (newPos.isLua == true) {
				msgInfo += 'HScript:';
				newPos.showLine = false;
			}
			#end
			if (newPos.showLine == true) {
				msgInfo += '${newPos.lineNumber}:';
			}
			msgInfo += ' $x';
			if (PlayState.instance != null)
				PlayState.instance.addTextToDebug('FATAL: $msgInfo', 0xFFBB0000);
		}
		#end

		#if LUA_ALLOWED Lua.set_callbacks_function(cpp.Callable.fromStaticFunction(psychlua.CallbackHandler.call)); #end
		Controls.instance = new Controls();
		ClientPrefs.loadDefaultKeys();
		#if ACHIEVEMENTS_ALLOWED Achievements.load(); #end
		
		#if mobile
		_canvasStageW = stageWidth;
		_canvasStageH = stageHeight;

		FlxG.signals.postGameStart.addOnce(() -> {
			FlxG.scaleMode = new MobileScaleMode();
			installMobileCanvasGuard();
		});
		#end
		
		// 使用计算后的 width/height 和 zoom
		// 移动端（方案B'）：基础 assets 内嵌但 TouchPad/xml 等走 FileSystem 直读（CWD=数据根），
		// 首启缺文件时先进 CopyState 全量拷贝（真机验证过的老逻辑）；
		// 原版周数据/内容包缺失由 MainMenu 的 MessageBox 提示、Advanced → Import Data Pack 进 BootDataState
		addChild(new FlxGame(game.width, game.height, #if COPYSTATE_ALLOWED !CopyState.checkExistingFiles() ? CopyState : #end game.initialState, #if (flixel < "5.0.0") game.zoom, #end game.framerate, game.framerate, game.skipSplash, game.startFullscreen));

		// 全局屏幕日志：挂在 FlxG.game 上，切换 state 不会跟着消失
		debug.ScreenLog.attach();
		#if CRASH_HANDLER
		// 崩溃蓝屏：同样挂在 FlxG.game 上，崩坏的 state 每帧抛异常也画得出来
		BlueScreenCrashHandler.attach();
		#end

		// 应用保存的渲染分辨率（如果设置）并尝试改善字体清晰度
		#if !mobile
		#if (cpp || hl)
		// 启动时：如果 useDpiSettings 为 true，则不 resize 物理窗口
		var startupResize:Bool = !ClientPrefs.data.useDpiSettings;
		applyRenderResolution(renderResIdx, wideScreen, startupResize);
		#end
		#end

		fpsVar = new FPSCounter(10, 3, 0xFFFFFF);
		addChild(fpsVar);
		Lib.current.stage.align = "tl";
		Lib.current.stage.scaleMode = StageScaleMode.NO_SCALE;
		if(fpsVar != null) {
			fpsVar.visible = ClientPrefs.data.showFPS;
		}

		#if (linux || mac)
		var icon = Image.fromFile("icon.png");
		Lib.current.stage.window.setIcon(icon);
		#end

		#if html5
		FlxG.autoPause = false;
		FlxG.mouse.visible = false;
		#end

		FlxG.fixedTimestep = false;
		FlxG.game.focusLostFramerate = #if mobile 30 #else 60 #end;
		#if web
		FlxG.keys.preventDefaultKeys.push(TAB);
		#else
		FlxG.keys.preventDefaultKeys = [TAB];
		#end

		// 闲置节能（FPS 减速器）：无输入一段时间后降帧省电，任意输入恢复（backend.IdleFPSManager）
		IdleFPSManager.init();

		#if (android && !ADPF_OFF)
		// Android ADPF：每帧上报实际 CPU 耗时，让 CPU governor 提前升降频。
		// 必须在游戏主线程初始化（tid 取的是调用线程）；-D ADPF_OFF 可整段关掉。
		mobile.backend.AndroidADPF.init();
		#end

		#if CRASH_HANDLER
		BlueScreenCrashHandler.install();
		#end

		#if DISCORD_ALLOWED
		DiscordClient.prepare();
		#end
		
		#if desktop FlxG.stage.addEventListener(KeyboardEvent.KEY_UP, toggleFullScreen); #end

		#if mobile
		#if android FlxG.android.preventDefaultKeys = [BACK]; #end
		LimeSystem.allowScreenTimeout = ClientPrefs.data.screensaver;
		#end

		// shader coords fix
		FlxG.signals.gameResized.add(function (w, h) {
			if(fpsVar != null)
				fpsVar.positionFPS(10, 3, Math.min(w / FlxG.width, h / FlxG.height));
		     if (FlxG.cameras != null) {
			   for (cam in FlxG.cameras.list) {
				if (cam != null && cam.filters != null)
					resetSpriteCache(cam.flashSprite);
			   }
			}

			if (FlxG.game != null)
			resetSpriteCache(FlxG.game);
		});

        ClientPrefs.data.sessionStartTime = Date.now().getTime();

        var currentApp = Application.current;
        if (currentApp != null)
        {
            currentApp.onExit.add(function(code:Int) {
                saveSessionPlaytime();
            });
        }

        #if (cpp || hl)
        Lib.current.stage.window.onClose.add(function() {
            saveSessionPlaytime();
            return true;
        });
        #end
	}

	public static function getResolutionNames(?wideScreen:Bool = null):Array<String>
	{
		if (wideScreen == null)
		{
			wideScreen = ClientPrefs.data != null && Reflect.hasField(ClientPrefs.data, 'wideScreen') && cast ClientPrefs.data.wideScreen;
		}

		if (wideScreen)
		{
			return [
				"1680x720",
				"2520x1080",
				"3360x1440",
				"5040x2160"
			];
		}

		return [
			"1280x720",
			"1600x900",
			"1920x1080",
			"2560x1440",
			"3840x2160"
		];
	}

	public static function getRenderResolutionIndex(value:Dynamic, ?wideScreen:Bool = null, ?fallback:Int = 0):Int
	{
		var names:Array<String> = getResolutionNames(wideScreen);
		if (value == null) return fallback;

		if (Std.isOfType(value, String))
		{
			var label:String = StringTools.trim(cast value);
			var idx:Int = names.indexOf(label);
			if (idx >= 0) return idx;

			var parsed:Null<Int> = Std.parseInt(label);
			if (parsed != null) return parsed;

			return fallback;
		}

		try
		{
			return Std.int(value);
		}
		catch (e:Dynamic)
		{
			return fallback;
		}
	}

	// 分辨率预设 - 宽屏模式下直接返回21:9比例
	public static function getResolutionPreset(resIdx:Int, ?wideScreen:Bool = null):Array<Int>
	{
		var presets:Array<Array<Int>> = [
			[1280, 720],
			[1600, 900],
			[1920, 1080],
			[2560, 1440],
			[3840, 2160]
		];

		if (wideScreen == null)
		{
			wideScreen = ClientPrefs.data != null && Reflect.hasField(ClientPrefs.data, 'wideScreen') && cast ClientPrefs.data.wideScreen;
		}

		// 宽屏模式：返回21:9比例的分辨率
		if (wideScreen)
		{
			var widePresets:Array<Array<Int>> = [
				[Math.round(720 * 21.0 / 9.0), 720],   // 1680x720
				[Math.round(1080 * 21.0 / 9.0), 1080], // 2520x1080
				[Math.round(1440 * 21.0 / 9.0), 1440], // 3360x1440
				[Math.round(2160 * 21.0 / 9.0), 2160]  // 5040x2160
			];
			if (resIdx >= 0 && resIdx < widePresets.length)
				return widePresets[resIdx];
			return widePresets[0];
		}

		// 普通模式
		if (resIdx >= 0 && resIdx < presets.length)
			return presets[resIdx];
		return presets[0];
	}

	#if mobile
	/**
	 * 移动端逻辑画布尺寸（启动与运行中切换的唯一实现）。
	 * 宽屏开 → 画布 = 屏幕比例（等比铺满、不变形）；宽屏关 → 1280x720（16:9，两侧留黑边）。
	 */
	public static function mobileCanvasSize(stageW:Int, stageH:Int, wide:Bool):{w:Int, h:Int}
	{
		var w:Int = wide ? Math.round(720 * 21.0 / 9.0) : 1280;
		var h:Int = 720;

		if (wide && stageW > 0 && stageH > 0)
		{
			var zoom:Float = Math.min(stageW / w, stageH / h);
			if (zoom > 0)
			{
				w = Math.ceil(stageW / zoom);
				h = Math.ceil(stageH / zoom);
			}
		}

		return {w: w, h: h};
	}

	// ---- 实时画布状态 ----
	static var _canvasApplyLock:Bool = false; // 防重入（scaleMode 赋值会同步触发 onMeasure）
	static var _canvasStageW:Int = 0;
	static var _canvasStageH:Int = 0;
	static var _guardLastWide:Bool = false;   // 帧守卫上一帧看到的 ClientPrefs 值
	static var _guardReady:Bool = false;
	static var _screenRebuildPending:Bool = false;

	/**
	 * 移动端宽屏开关的「实时落地」：按当前屏幕比例重算逻辑画布 → 重建 scaleMode → 搬相机视口。
	 *
	 * 三步缺一不可（此前只做前两步，真机表现就是「画面被直接拉伸」）：
	 * 1. FlxG.initialWidth/Height —— BaseScaleMode.onMeasure 每次都拿它复位 FlxG.width/height；
	 *    不改它，scaleMode 就是拿开机那套 16:9 画布去铺满 20:9 屏幕 = 非等比拉伸。
	 * 2. 重建 MobileScaleMode —— 赋值即 game.onResize(null)，重算 gameSize / scale / offset。
	 * 3. 相机视口 —— flixel 只在 FlxCamera 构造时读一次 FlxG.width/height，
	 *    FlxG.cameras.resize() 里的 onResize() 只改 scrollRect/scale，**不动 width/height**。
	 *    画布变大而相机还是旧视口 → 画面被放大却铺不满、UI 越界，看起来同样是"拉伸"。
	 *
	 * @return 画布是否真的变了（调用方/守卫据此决定要不要重建当前界面）
	 */
	public static function refreshMobileCanvas(?wide:Bool = null):Bool
	{
		return applyMobileCanvas(wide, true);
	}

	static function applyMobileCanvas(?wide:Bool, rebuildScreen:Bool):Bool
	{
		if (FlxG.game == null || _canvasApplyLock) return false;

		var sw:Int = Lib.current.stage.stageWidth;
		var sh:Int = Lib.current.stage.stageHeight;
		if (sw <= 0 || sh <= 0) return false;

		if (wide == null)
			wide = ClientPrefs.data != null
				&& Reflect.hasField(ClientPrefs.data, 'wideScreen')
				&& cast Reflect.field(ClientPrefs.data, 'wideScreen');

		_canvasStageW = sw;
		_canvasStageH = sh;

		var size = mobileCanvasSize(sw, sh, wide);
		var oldW:Int = FlxG.width;
		var oldH:Int = FlxG.height;

		if (oldW == size.w && oldH == size.h
			&& FlxG.initialWidth == size.w && FlxG.initialHeight == size.h
			&& Std.isOfType(FlxG.scaleMode, MobileScaleMode))
			return false;

		_canvasApplyLock = true;
		try
		{
			@:privateAccess FlxG.initialWidth = size.w;
			@:privateAccess FlxG.initialHeight = size.h;

			// 赋值即 onMeasure：FlxG.width/height + gameSize/scale/offset 全部按新画布重算。
			// 画布尺寸显式传给 scaleMode，不依赖 initialWidth 那条私有通路是否生效。
			FlxG.scaleMode = new MobileScaleMode(size.w, size.h, wide);

			if (oldW > 0 && oldH > 0 && (oldW != FlxG.width || oldH != FlxG.height))
				resizeCamerasForCanvas(oldW, oldH, FlxG.width, FlxG.height);
		}
		catch (e:Dynamic)
		{
			trace('[Main] refreshMobileCanvas failed: $e');
		}
		_canvasApplyLock = false;

		if (rebuildScreen) requestScreenRebuild();
		return true;
	}

	/**
	 * 画布变了，相机的 width/height（游戏像素视口）也得跟着搬。
	 * 按轴缩放而不是一律写成画布尺寸，保留 HUD/编辑器相机被显式指定过的小视口比例。
	 */
	static function resizeCamerasForCanvas(oldW:Int, oldH:Int, newW:Int, newH:Int):Void
	{
		if (FlxG.cameras == null || oldW <= 0 || oldH <= 0) return;

		var sx:Float = newW / oldW;
		var sy:Float = newH / oldH;

		for (cam in FlxG.cameras.list)
		{
			if (cam == null) continue;
			try
			{
				cam.x = Math.round(cam.x * sx);
				cam.y = Math.round(cam.y * sy);
				cam.width = Std.int(Math.max(1, cam.width * sx));
				cam.height = Std.int(Math.max(1, cam.height * sy));
			}
			catch (e:Dynamic) {}
		}

		@:privateAccess FlxG.cameras.resize();
	}

	/**
	 * 画布变了以后，当前这一屏的布局还是按旧画布算的（设置菜单尤其明显：整片挤在左上角）。
	 * 只重建设置界面（无参构造、不碰歌曲流程）；其它状态一律不动 —— 重建 PlayState 会重开歌曲。
	 * 延时到下一个 preUpdate：FlxG.switchState 只是排队，不会在选项回调里当场销毁正在 update 的控件。
	 */
	static function requestScreenRebuild():Void
	{
		if (_screenRebuildPending || FlxG.game == null) return;

		var st = @:privateAccess FlxG.game._state;
		if (st == null) return;
		if (!Std.isOfType(st, options.keoptions.KEOptionsMenu)
			&& !Std.isOfType(st, options.OptionsState)
			&& !Std.isOfType(st, options.OptionsPageState)) return;

		_screenRebuildPending = true;
		FlxG.signals.preUpdate.addOnce(function()
		{
			_screenRebuildPending = false;
			if (FlxG.game == null) return;

			var cur = @:privateAccess FlxG.game._state;
			try
			{
				ClientPrefs.saveSettings(); // 重建会跳过一次"返回时保存"，这里先落盘

				if (Std.isOfType(cur, options.keoptions.KEOptionsMenu))
				{
					var menu:options.keoptions.KEOptionsMenu = cast cur;
					options.keoptions.KEOptionsMenu.pendingCatIndex = menu.selectedCatIndex;
					// 停在 Mobile Options 子页的话，重建后原样打开（新画布，排版才对）
					if (menu.subState != null && Std.isOfType(menu.subState, mobile.options.MobileOptionsSubState))
						options.keoptions.KEOptionsMenu.pendingSubStateClass = mobile.options.MobileOptionsSubState;
					FlxG.switchState(new options.keoptions.KEOptionsMenu(options.keoptions.KEOptionsMenu.isInPause));
				}
				else if (Std.isOfType(cur, options.OptionsPageState))
				{
					// 分页要一堆构造参数（分类表 / 回调闭包），重建容易踩到旧 state 的引用；
					// 直接退回大类页 —— 和它自己按返回钮的落点一致。
					FlxG.switchState(new options.OptionsState());
				}
				else if (Std.isOfType(cur, options.OptionsState))
				{
					FlxG.switchState(new options.OptionsState());
				}
			}
			catch (e:Dynamic)
			{
				trace('[Main] screen rebuild failed: $e');
			}
		});
	}

	/**
	 * 帧守卫：任何入口（旧设置页 / 脚本 / 异常路径）改了 wideScreen，或屏幕尺寸本身变了，
	 * 下一帧把画布同步过去 —— 不再依赖每个选项都记得调 refreshMobileCanvas。
	 */
	static function installMobileCanvasGuard():Void
	{
		_guardReady = false;
		FlxG.signals.preUpdate.add(function()
		{
			if (FlxG.game == null || ClientPrefs.data == null) return;

			var wide:Bool = Reflect.hasField(ClientPrefs.data, 'wideScreen')
				&& cast Reflect.field(ClientPrefs.data, 'wideScreen');

			if (!_guardReady)
			{
				// 首帧只记录：此时 ClientPrefs 刚 load 完，画布是启动时按存档算好的，
				// 这里绝不能"看画布和开关不一致就改" —— 会把开机画布又刷一遍。
				_guardReady = true;
				_guardLastWide = wide;
				return;
			}

			var sw:Int = Lib.current.stage.stageWidth;
			var sh:Int = Lib.current.stage.stageHeight;

			var wideChanged:Bool = wide != _guardLastWide;
			var sizeChanged:Bool = sw != _canvasStageW || sh != _canvasStageH;

			// 软键盘（PsychUIInputText 打开 textInputEnabled）会把窗口临时压扁：不能当成屏幕尺寸变化，
			// 否则打字时会一路"改画布 → 重建界面 → 失焦 → 键盘收起"来回抖。
			if (!wideChanged && sizeChanged && FlxG.stage != null && FlxG.stage.window != null
				&& FlxG.stage.window.textInputEnabled)
				return;

			if (wideChanged || sizeChanged)
			{
				_guardLastWide = wide;
				applyMobileCanvas(wide, true);
			}
		});
	}
	#end

	#if (cpp || hl)
	/**
	 * 应用渲染分辨率。
	 * @param resIdx       可以是标签字符串 / 整数索引；-1 或 null 表示从 ClientPrefs 读取
	 * @param wideScreen   null 表示从 ClientPrefs 读取
	 * @param resizeWindow 是否调整物理窗口大小（DPI 模式下应当为 false）
	 *
	 * 关键修复：不再内部重复判断 useDpiSettings，完全由调用方通过 resizeWindow 决定。
	 * mobile 编译目标下不碰物理窗口，改为把宽屏/画布变更转给 refreshMobileCanvas()。
	 */
	public static function applyRenderResolution(?resIdx:Dynamic = -1, ?wideScreen:Bool = null, ?resizeWindow:Bool = true):Void
	{
		#if mobile
		// 移动端没有物理窗口可 resize：宽屏/分辨率全部落到「重算逻辑画布」这一条路上，
		// 否则这里的 return 会让 KE / Win10 设置页的宽屏开关变成纯存档改动（要重启才生效）。
		refreshMobileCanvas(wideScreen);
		return;
		#else
		if (ClientPrefs.data == null) return;

		if (resIdx == null || (Std.isOfType(resIdx, Int) && (cast resIdx:Int) == -1))
			resIdx = ClientPrefs.data.renderResolution;

		if (wideScreen == null)
			wideScreen = Reflect.hasField(ClientPrefs.data, 'wideScreen')
				&& cast Reflect.field(ClientPrefs.data, 'wideScreen');

		var resolvedIndex:Int = getRenderResolutionIndex(resIdx, wideScreen, 0);
		var resolved:Array<Int> = getResolutionPreset(resolvedIndex, wideScreen);

		var stageW:Int = resolved[0];
		var stageH:Int = resolved[1];

		// ---- 1. 窗口物理尺寸（仅由 resizeWindow 决定，不再叠加 useDpi 判断）----
		if (resizeWindow)
		{
			try
			{
				var window = Lib.current.stage.window;
				window.resize(stageW, stageH);
				var b = window.display.bounds;
				window.x = Std.int(b.x + (b.width  - stageW) / 2);
				window.y = Std.int(b.y + (b.height - stageH) / 2);
				Lib.current.stage.quality = openfl.display.StageQuality.BEST;
			}
			catch (e:Dynamic) {}
		}

		// ---- 2. OpenFL stage 逻辑尺寸 ----
		var logicalOK:Bool = false;
		try
		{
			@:privateAccess Lib.current.stage.__setLogicalSize(stageW, stageH);
			logicalOK = true;
		}
		catch (e:Dynamic) {}

		// ---- 3. Flixel 逻辑画布尺寸（这一步失败必须让上层知道）----
		// 注意 FlxG.resizeGame 只是按当前 scaleMode 重新 measure 一次，真正决定画布大小的是
		// FlxG.initialWidth/Height（BaseScaleMode.onMeasure 每次都拿它复位 FlxG.width/height）。
		// 只在启动时由 FlxGame 构造参数设一次，运行中改分辨率 / 切宽屏不跟着改的话，
		// 画布还是开机那套比例，而窗口已拉成 21:9 → RatioScaleMode 只能两侧留大黑边。
		try
		{
			@:privateAccess FlxG.initialWidth = stageW;
			@:privateAccess FlxG.initialHeight = stageH;
		}
		catch (e:Dynamic) {}
		FlxG.resizeGame(stageW, stageH);

		// ---- 4. 缩放模式 ----
		FlxG.scaleMode = new flixel.system.scaleModes.RatioScaleMode(false);

		// ---- 5. 清理渲染缓存 ----
		try
		{
			if (FlxG.cameras != null)
				for (cam in FlxG.cameras.list)
					try { resetSpriteCache(cam.flashSprite); } catch (e:Dynamic) {}
			resetSpriteCache(FlxG.game);
		}
		catch (e:Dynamic) {}
		#end
	}
	#end

	static function resetSpriteCache(sprite:Sprite):Void {
		@:privateAccess {
		        sprite.__cacheBitmap = null;
			sprite.__cacheBitmapData = null;
		}
	}

	function toggleFullScreen(event:KeyboardEvent) {
		#if !mobile
		// 移动端始终全屏，切换全屏会触发窗口 resize，直接不编译
		if (Controls.instance.justReleased('fullscreen'))
			FlxG.fullscreen = !FlxG.fullscreen;
		#end
	}
	
	public static function saveSessionPlaytime():Void
	{
		if (ClientPrefs.data.sessionStartTime > 0)
		{
			var currentTime:Float = Date.now().getTime();
			var sessionSeconds:Float = (currentTime - ClientPrefs.data.sessionStartTime) / 1000;
			ClientPrefs.data.totalPlaytime += sessionSeconds;
			ClientPrefs.saveSettings();
			ClientPrefs.data.sessionStartTime = 0;
		}
	}
}
