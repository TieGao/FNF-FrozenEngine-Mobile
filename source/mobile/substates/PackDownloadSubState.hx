package mobile.substates;

import backend.Language;
import backend.Paths;
import backend.UpdateChecker;
import backend.update.HttpFile;
import mobile.backend.StorageUtil;
import mobile.backend.TouchUtil;
import objects.MessageBox;

import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxState;
import flixel.group.FlxGroup;
import flixel.math.FlxMath;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;

import haxe.Json;

import openfl.events.Event;
import openfl.events.IOErrorEvent;
import openfl.events.SecurityErrorEvent;
import openfl.net.URLLoader;
import openfl.net.URLLoaderDataFormat;
import openfl.net.URLRequest;

#if cpp
import sys.FileSystem;
#end

using StringTools;

/** 清单里一条可下载的内容包。`base_game` = 原版数据包（assets/base_game）。 */
typedef DownloadablePack = {
	var path:String;
	var name:String;
	var version:String;
	var url:String;
	var size:Int;
	var mirrors:Array<String>;
}

/**
 * 在线下载资源包（内容包 / 原版数据包）。
 *
 * 清单直接复用更新检查那份 `update.json`：`packs[]` 里每条带 `download`（直链）与可选的 `size` / `mirrors`，
 * 缺 `download` 的条目只参与「有新版本」提示，不进下载列表。
 *
 * 下载走 `backend.update.HttpFile`（4MB Range 分块 + `.part` 断点续传 + 重试 + 镜像回退），
 * 拿到 zip 之后不自己解压 —— 直接把路径交给 `BootDataState.initialZipPath`，
 * 解压 / 覆盖 / 写数据根全走它那条已经在实机跑过无数次的流式管线。
 */
class PackDownloadSubState extends MusicBeatSubstate
{
	/** 下载完的临时文件落点：数据根下的 downloads/，不进 content/ 扫描范围。 */
	static inline var ROW_H:Float = 92;
	static inline var MAX_ROWS:Int = 6;

	var entries:Array<DownloadablePack> = [];
	var rows:FlxGroup;

	var titleText:FlxText;
	var hintText:FlxText;
	var statusText:FlxText;
	var closeBtn:FlxSprite;
	var closeTxt:FlxText;

	var rowSprites:Array<FlxSprite> = [];
	var rowTexts:Array<FlxText> = [];
	var rowActions:Array<FlxText> = [];

	var fetcher:URLLoader = null;
	var downloader:HttpFile = null;
	var activeIndex:Int = -1;

	override function create()
	{
		super.create();

		FlxG.mouse.visible = true;

		var bg:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		bg.alpha = 0.72;
		bg.scrollFactor.set();
		add(bg);

		titleText = makeText(40, 34, FlxG.width - 80, Language.getPhrase('pack.dl.title', 'Download content packs'), 30, FlxColor.WHITE, CENTER);
		add(titleText);

		hintText = makeText(40, 72, FlxG.width - 80, '', 16, 0xFFC8C8D8, CENTER);
		hintText.wordWrap = true;
		add(hintText);

		rows = new FlxGroup();
		add(rows);

		statusText = makeText(40, FlxG.height - 84, FlxG.width - 80, '', 18, FlxColor.WHITE, CENTER);
		add(statusText);

		closeBtn = new FlxSprite((FlxG.width - 260) / 2, FlxG.height - 52).makeGraphic(260, 40, 0xFF3A3A52);
		closeBtn.scrollFactor.set();
		add(closeBtn);
		closeTxt = makeText(closeBtn.x, closeBtn.y + 11, closeBtn.width, Language.getPhrase('pack.dl.close', 'Close'), 20, FlxColor.WHITE, CENTER);
		add(closeTxt);

		hintText.text = Language.getPhrase('pack.dl.loading', 'Loading the pack list...');
		fetchManifest();
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (controls.BACK)
		{
			// 下载中点返回 = 取消（已下的部分留在 .part 里，下次接着下）
			if (downloader != null)
			{
				downloader.cancel();
				onDownloadCancelled();
			}
			else
				close();
			return;
		}

		if (closeBtn != null && pointerJustPressed(closeBtn) && downloader == null)
		{
			close();
			return;
		}

		if (downloader == null && entries.length > 0)
		{
			for (i in 0...rowSprites.length)
			{
				if (pointerJustPressed(rowSprites[i]))
				{
					startDownload(i);
					return;
				}
			}
		}
	}

	// ============================================================
	//  清单
	// ============================================================

	function fetchManifest():Void
	{
		fetcher = new URLLoader();
		fetcher.dataFormat = URLLoaderDataFormat.TEXT;
		fetcher.addEventListener(Event.COMPLETE, function(_) onManifest(cast fetcher.data));
		fetcher.addEventListener(IOErrorEvent.IO_ERROR, function(_) onManifestError(Language.getPhrase('pack.dl.err.net', 'Network error')));
		fetcher.addEventListener(SecurityErrorEvent.SECURITY_ERROR,
			function(_) onManifestError(Language.getPhrase('pack.dl.err.security', 'Connection refused')));

		try
		{
			fetcher.load(new URLRequest(UpdateChecker.MANIFEST_URL));
		}
		catch (e:Dynamic)
		{
			onManifestError(Language.getPhrase('pack.dl.err.request', 'Request failed'));
		}
	}

	function onManifest(raw:String):Void
	{
		fetcher = null;
		var manifest:Dynamic = null;
		try manifest = Json.parse(raw) catch (e:Dynamic) manifest = null;

		if (manifest == null)
		{
			onManifestError(Language.getPhrase('pack.dl.err.manifest', 'Cannot read the pack list.'));
			return;
		}

		entries = parsePacks(manifest);
		if (entries.length < 1)
		{
			onManifestError(Language.getPhrase('pack.dl.err.empty_list', 'No downloadable packs were listed.'));
			return;
		}

		hintText.text = Language.getPhrase('pack.dl.hint',
			'Tap a pack to download it into the data root. Existing files are overwritten; downloads resume after a drop.');
		buildRows();
	}

	function onManifestError(reason:String):Void
	{
		fetcher = null;
		hintText.text = reason;
		statusText.text = '';
	}

	/** 解析 `packs[]`：只收带 `download` 直链的条目，顺带把 `base` 数据包排在第一位。 */
	static function parsePacks(manifest:Dynamic):Array<DownloadablePack>
	{
		var out:Array<DownloadablePack> = [];

		var base:Dynamic = Reflect.field(manifest, 'base');
		if (base != null)
		{
			var entry:DownloadablePack = packFrom(base, 'base_game');
			if (entry != null) out.push(entry);
		}

		var packs:Dynamic = Reflect.field(manifest, 'packs');
		if (packs != null && Std.isOfType(packs, Array))
		{
			for (item in cast(packs, Array<Dynamic>))
			{
				var p:String = item.path;
				var entry:DownloadablePack = packFrom(item, p);
				if (entry != null) out.push(entry);
			}
		}
		return out;
	}

	static function packFrom(item:Dynamic, fallbackPath:String):DownloadablePack
	{
		if (item == null) return null;
		var url:String = null;
		var raw:Dynamic = Reflect.field(item, 'download');
		if (raw != null) url = '' + raw;
		if (url == null || url.length < 1) return null;

		var path:String = fallbackPath;
		var p:Dynamic = Reflect.field(item, 'path');
		if (p != null && ('' + p).length > 0) path = '' + p;

		var name:String = path;
		var n:Dynamic = Reflect.field(item, 'name');
		if (n != null && ('' + n).length > 0) name = '' + n;

		var version:String = '';
		var v:Dynamic = Reflect.field(item, 'version');
		if (v != null) version = '' + v;

		var size:Int = 0;
		var s:Dynamic = Reflect.field(item, 'size');
		if (s != null) size = Std.int(s);

		var mirrors:Array<String> = [];
		var m:Dynamic = Reflect.field(item, 'mirrors');
		if (m != null && Std.isOfType(m, Array))
		{
			for (mm in cast(m, Array<Dynamic>))
				if (mm != null) mirrors.push('' + mm);
		}

		return {path: path, name: name, version: version, url: url, size: size, mirrors: mirrors};
	}

	// ============================================================
	//  列表 UI
	// ============================================================

	function buildRows():Void
	{
		rows.clear();
		rowSprites = [];
		rowTexts = [];
		rowActions = [];

		var shown:Int = Std.int(Math.min(entries.length, MAX_ROWS));
		var w:Float = Math.min(FlxG.width - 80, 900);
		var x:Float = (FlxG.width - w) / 2;
		var y0:Float = 118;
		// 行高自适应：矮屏（或宽屏切换后的窄画布）下把行压扁，别让列表压到底部按钮上
		var avail:Float = FlxG.height - y0 - 130;
		var rowH:Float = Math.max(64, Math.min(ROW_H, avail / shown - 10));
		var gap:Float = Math.max(4, Math.min(10, rowH * 0.12));

		for (i in 0...shown)
		{
			var e:DownloadablePack = entries[i];
			var y:Float = y0 + i * (rowH + gap);

			var spr:FlxSprite = new FlxSprite(x, y).makeGraphic(Std.int(w), Std.int(rowH), 0xFF2E2E44);
			spr.scrollFactor.set();
			rows.add(spr);
			rowSprites.push(spr);

			var installed:String = installedVersion(e.path);
			var line2:String;
			if (installed.length < 1)
				line2 = Language.getPhrase('pack.dl.installed.none', 'Not installed');
			else if (e.version.length > 0 && installed != e.version)
				line2 = Language.getPhrase('pack.dl.installed.old', 'Installed v{1} -> online v{2}', [installed, e.version]);
			else
				line2 = Language.getPhrase('pack.dl.installed.same', 'Installed v{1}', [installed]);

			var nameSize:Int = (rowH < 76) ? 20 : 24;
			var txt:FlxText = makeText(x + 24, y + (rowH - 52) * 0.5 + 4, w - 200, e.name, nameSize, FlxColor.WHITE, LEFT);
			rows.add(txt);
			rowTexts.push(txt);

			var sub:FlxText = makeText(x + 24, y + (rowH - 52) * 0.5 + 32, w - 200, line2, 16, 0xFFC8C8D8, LEFT);
			rows.add(sub);

			var act:FlxText = makeText(x + w - 176, y + (rowH - 26) * 0.5, 152, actionLabel(installed, e.version), 20, 0xFF9FE08F, RIGHT);
			rows.add(act);
			rowActions.push(act);
		}

		if (entries.length > shown)
			statusText.text = Language.getPhrase('pack.dl.more', 'Only the first {1} packs are listed.', ['' + shown]);
	}

	function actionLabel(installed:String, online:String):String
	{
		if (installed.length < 1) return Language.getPhrase('pack.dl.action.install', 'DOWNLOAD');
		if (online.length > 0 && installed != online) return Language.getPhrase('pack.dl.action.update', 'UPDATE');
		return Language.getPhrase('pack.dl.action.reinstall', 'RE-DOWNLOAD');
	}

	/** 已装版本：content 包读 pack.json，原版数据包只要有 assets/week2 就算装过（版本未知）。 */
	function installedVersion(path:String):String
	{
		if (path == 'base_game')
			return states.BootDataState.checkBaseGameData() ? '1.0.0' : '';

		var info = backend.ContentPacks.getInfo(path);
		if (info != null && info.version != null) return info.version;
		return '';
	}

	// ============================================================
	//  下载
	// ============================================================

	function startDownload(index:Int):Void
	{
		if (index < 0 || index >= entries.length || downloader != null) return;

		var e:DownloadablePack = entries[index];
		var dest:String = Paths.getDownloadCacheDir() + urlFileName(e.url);
		#if cpp
		StorageUtil.mkDirs(haxe.io.Path.directory(dest));
		#end

		activeIndex = index;
		statusText.text = Language.getPhrase('pack.dl.starting', 'Downloading {1}...', [e.name]);

		downloader = new HttpFile(e.url, dest, e.size, e.mirrors, function(p:Float) onDownloadProgress(e, p), function(err:String) onDownloadDone(e, dest, err),
			onDownloadCancelled);
		downloader.start();
	}

	function onDownloadProgress(e:DownloadablePack, p:Float):Void
	{
		if (activeIndex < 0 || activeIndex >= rowActions.length) return;

		var percent:String = (p >= 0) ? '${Std.int(p * 100)}%' : '';
		var bytes:Float = (downloader != null) ? downloader.downloaded / (1024 * 1024) : 0;
		rowActions[activeIndex].text = (percent.length > 0) ? '$percent' : '';
		rowActions[activeIndex].color = 0xFFFFE08A;
		statusText.text = (percent.length > 0)
			? Language.getPhrase('pack.dl.progress', 'Downloading {1}: {2}% of {3} MB', [e.name, Std.string(Std.int(p * 100)), Std.string(Std.int(bytes * 10) / 10)])
			: Language.getPhrase('pack.dl.progress.nosize', 'Downloading {1}: {2} MB', [e.name, Std.string(Std.int(bytes * 10) / 10)]);
	}

	function onDownloadCancelled():Void
	{
		downloader = null;
		var idx:Int = activeIndex;
		activeIndex = -1;
		statusText.text = Language.getPhrase('pack.dl.cancelled', 'Download cancelled. Tap again to resume.');
		if (idx >= 0 && idx < rowActions.length && idx < entries.length)
		{
			rowActions[idx].color = 0xFF9FE08F;
			rowActions[idx].text = actionLabel(installedVersion(entries[idx].path), entries[idx].version);
		}
	}

	function onDownloadDone(e:DownloadablePack, dest:String, error:String):Void
	{
		downloader = null;
		var idx:Int = activeIndex;
		activeIndex = -1;

		if (error != null)
		{
			statusText.text = '';
			if (idx >= 0 && idx < rowActions.length)
			{
				rowActions[idx].color = 0xFF9FE08F;
				rowActions[idx].text = actionLabel(installedVersion(e.path), e.version);
			}
			MessageBox.show(Language.getPhrase('pack.dl.err.title', 'Download failed'), error, MESSAGE, null, 6.0);
			return;
		}

		// 交给 BootDataState 的流式解压管线；它解完会回到 MainMenu/ModsMenu 的 onExit
		states.BootDataState.initialZipPath = dest;
		close();
		FlxG.switchState(new states.BootDataState());
	}

	// ============================================================
	//  工具
	// ============================================================

	function pointerJustPressed(spr:FlxSprite):Bool
	{
		if (spr == null) return false;
		return (TouchUtil.justPressed && TouchUtil.overlaps(spr)) || (FlxG.mouse.justPressed && FlxG.mouse.overlaps(spr));
	}

	function makeText(x:Float, y:Float, width:Float, text:String, size:Int, color:FlxColor, align:FlxTextAlign):FlxText
	{
		var t:FlxText = new FlxText(x, y, width, text, size);
		t.setFormat(Paths.font('vcr.ttf'), size, color, align, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		t.borderSize = 2;
		t.scrollFactor.set();
		return t;
	}

	static function urlFileName(url:String):String
	{
		var clean:String = url;
		var q:Int = clean.indexOf('?');
		if (q >= 0) clean = clean.substr(0, q);
		var slash:Int = clean.lastIndexOf('/');
		var name:String = (slash >= 0) ? clean.substr(slash + 1) : clean;
		if (name.length < 1) name = 'pack.zip';
		return name;
	}
}
