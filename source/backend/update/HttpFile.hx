package backend.update;

import flixel.util.FlxTimer;

import openfl.events.Event;
import openfl.events.IOErrorEvent;
import openfl.events.SecurityErrorEvent;
import openfl.net.URLLoader;
import openfl.net.URLLoaderDataFormat;
import openfl.net.URLRequest;
import openfl.net.URLRequestHeader;

#if sys
import sys.FileSystem;
import sys.io.File;
import sys.io.FileOutput;
#end

/**
 * 分块 HTTP 下载：Range 逐段拉取、断点续传、失败重试、镜像回退。
 *
 * 为什么不用一次 URLLoader 拉完：lime 的原生后端把整个响应体收进内存
 * （NativeHTTPRequest 的 WRITEFUNCTION 就是 buffer.addBytes），内容包动辄上百 MB，
 * 一次拉会直接把内存顶穿（手机上必被杀），也没法显示真实进度。
 *
 * 续传状态放在 `<目标>.part` 里：进程退出、断网、点取消都不丢已下部分。
 *
 * 与主版 `backend/update/HttpFile.hx` 的差异：清单里的 `size` 允许缺省（= 0）。
 * 缺省时按「短读即 EOF」判断结束，多拉一个空 chunk 而已；size 有值时按 size 对齐
 * 并在实际长度不符时自动修正，不用因为清单写错就把整包判失败。
 */
class HttpFile
{
	public static inline var CHUNK:Int = 4 * 1024 * 1024;
	// 5 次、退避 2.5s 起：GitHub release 的冷对象会先回 504（CDN 去后端拉取超时），
	// 隔几秒重试就变 206 —— 3 次 1.2s 的节奏等不到它暖起来。
	static inline var RETRIES:Int = 5;
	static inline var CHUNK_TIMEOUT:Float = 90;

	/** 远端总字节数；0 = 清单没给，按短读结束。 */
	public var totalSize:Int = 0;
	public var downloaded(default, null):Int = 0;

	var url:String;
	var destPath:String;
	var partPath:String;
	var candidates:Array<String> = [];
	var candidateIndex:Int = 0;

	var loader:URLLoader = null;
	var timer:FlxTimer = null;
	var attempt:Int = 0;
	var done:Bool = false;
	var cancelled:Bool = false;

	var onProgress:Float->Void;
	var onFinish:String->Void;
	var onCancel:Void->Void;

	/**
	 * @param totalSize 远端文件总大小，0 = 未知（清单没给 size）
	 * @param mirrors   镜像模板，含 `{url}` 占位符则替换，否则当作前缀拼接
	 * @param onProgress 收到 [0,1]；总大小未知时传 -1
	 * @param onFinish  参数为 null 表示成功，否则是给玩家看的错误原因
	 */
	public function new(url:String, destPath:String, totalSize:Int, ?mirrors:Array<String>, ?onProgress:Float->Void, ?onFinish:String->Void,
			?onCancel:Void->Void)
	{
		this.url = url;
		this.destPath = destPath;
		this.totalSize = (totalSize > 0) ? totalSize : 0;
		this.onProgress = onProgress;
		this.onFinish = onFinish;
		this.onCancel = onCancel;

		candidates.push(url);
		if (mirrors != null)
		{
			for (template in mirrors)
			{
				var built:String = applyMirror(template, url);
				if (built != null && candidates.indexOf(built) < 0) candidates.push(built);
			}
		}
	}

	public function start():Void
	{
		if (done) return;
		if (url == null || url.length < 1)
		{
			finish(Language.getPhrase('pack.dl.err.nourl', 'This pack has no download link in the manifest.'));
			return;
		}

		partPath = destPath + '.part';
		ensureParent(destPath);

		// 已有 .part：从断点续传；比总大小还大说明清单换了版本，整份丢掉重来
		#if sys
		if (FileSystem.exists(partPath))
		{
			var size:Int = 0;
			try size = FileSystem.stat(partPath).size catch (e:Dynamic) size = 0;
			if (totalSize > 0 && size > totalSize)
			{
				truncatePart();
				size = 0;
			}
			downloaded = size;
		}
		#end

		if (totalSize > 0 && downloaded >= totalSize)
		{
			finish(null);
			return;
		}
		if (onProgress != null) onProgress(progress());

		requestChunk();
	}

	public function cancel():Void
	{
		if (done || cancelled) return;
		cancelled = true;
		stopTimer();
		closeLoader();
		done = true;
		if (onCancel != null) onCancel();
	}

	/** [0,1]，总大小未知时 -1。 */
	public function progress():Float
	{
		if (totalSize <= 0) return -1;
		return Math.min(1, downloaded / totalSize);
	}

	// ============================================================
	//  分块
	// ============================================================

	function requestChunk():Void
	{
		if (done || cancelled) return;

		var start:Int = downloaded;
		var want:Int = CHUNK;
		if (totalSize > 0) want = Std.int(Math.min(CHUNK, totalSize - start));
		if (want <= 0)
		{
			finish(null);
			return;
		}
		var end:Int = start + want - 1;

		var request:URLRequest = new URLRequest(candidates[candidateIndex]);
		request.requestHeaders = [new URLRequestHeader('Range', 'bytes=$start-$end')];

		loader = new URLLoader();
		loader.dataFormat = URLLoaderDataFormat.BINARY;
		loader.addEventListener(Event.COMPLETE, function(_) onChunk(start, want));
		loader.addEventListener(IOErrorEvent.IO_ERROR, function(_) retry(Language.getPhrase('pack.dl.err.net', 'Network error')));
		loader.addEventListener(SecurityErrorEvent.SECURITY_ERROR,
			function(_) retry(Language.getPhrase('pack.dl.err.security', 'Connection refused')));

		try
		{
			loader.load(request);
		}
		catch (e:Dynamic)
		{
			retry(Language.getPhrase('pack.dl.err.request', 'Request failed'));
			return;
		}

		stopTimer();
		timer = new FlxTimer();
		timer.start(CHUNK_TIMEOUT, function(_) {
			closeLoader();
			retry(Language.getPhrase('pack.dl.err.timeout', 'Timed out'));
		});
	}

	function onChunk(start:Int, want:Int):Void
	{
		stopTimer();
		if (done || cancelled) return;

		var bytes:haxe.io.Bytes = null;
		try bytes = cast loader.data catch (e:Dynamic) bytes = null;
		loader = null;

		if (bytes == null || bytes.length < 1)
		{
			// 空响应：已经下了东西就当正常收尾（某些镜像对越界 Range 回 200 空体）
			if (start > 0 && totalSize <= 0)
			{
				finish(null);
				return;
			}
			retry(Language.getPhrase('pack.dl.err.empty', 'Empty response'));
			return;
		}

		if (bytes.length > want)
		{
			// 服务器忽略了 Range，把整个文件塞回来了 —— 再写下去内存就炸了
			if (start > 0)
			{
				truncatePart();
				downloaded = 0;
				retry(Language.getPhrase('pack.dl.err.norange', 'Server does not support ranged downloads'));
			}
			else
				finish(Language.getPhrase('pack.dl.err.norange', 'Server does not support ranged downloads'));
			return;
		}

		if (!append(bytes))
		{
			finish(Language.getPhrase('pack.dl.err.write', 'Cannot write the downloaded file'));
			return;
		}

		var shortRead:Bool = bytes.length < want;
		downloaded = start + bytes.length;
		if (shortRead && totalSize > 0) totalSize = downloaded; // 清单 size 偏大：以实际为准
		attempt = 0;
		if (onProgress != null) onProgress(progress());

		if (shortRead) finish(null);
		else if (totalSize > 0 && downloaded >= totalSize) finish(null);
		else requestChunk();
	}

	function append(bytes:haxe.io.Bytes):Bool
	{
		#if sys
		try
		{
			var out:FileOutput = File.append(partPath, true);
			out.writeBytes(bytes, 0, bytes.length);
			out.close();
			return true;
		}
		catch (e:Dynamic)
		{
			trace('[HttpFile] 追加写入失败: $e');
			return false;
		}
		#else
		return false;
		#end
	}

	function truncatePart():Void
	{
		#if sys
		try
		{
			if (FileSystem.exists(partPath)) FileSystem.deleteFile(partPath);
		}
		catch (e:Dynamic) {}
		#end
	}

	// ============================================================
	//  失败处理
	// ============================================================

	function retry(reason:String):Void
	{
		if (done || cancelled) return;
		stopTimer();
		closeLoader();

		attempt++;
		if (attempt <= RETRIES)
		{
			timer = new FlxTimer();
			timer.start(2.5 * attempt, function(_) requestChunk());
			return;
		}

		// 当前源连续失败：换下一个镜像，已下部分保留
		attempt = 0;
		candidateIndex++;
		if (candidateIndex >= candidates.length)
		{
			finish(reason);
			return;
		}

		trace('[HttpFile] 切换下载源: ${candidates[candidateIndex]}');
		requestChunk();
	}

	function finish(error:String):Void
	{
		if (done) return;
		done = true;
		stopTimer();
		closeLoader();

		if (error == null)
		{
			#if sys
			try
			{
				if (FileSystem.exists(destPath)) FileSystem.deleteFile(destPath);
				FileSystem.rename(partPath, destPath);
			}
			catch (e:Dynamic)
			{
				error = Language.getPhrase('pack.dl.err.rename', 'Cannot finish the downloaded file: {1}', ['' + e]);
			}
			#else
			error = Language.getPhrase('pack.dl.err.unsupported', 'Downloads are not supported on this platform.');
			#end
		}

		if (onFinish != null) onFinish(error);
	}

	function stopTimer():Void
	{
		if (timer != null)
		{
			timer.cancel();
			timer = null;
		}
	}

	function closeLoader():Void
	{
		if (loader == null) return;
		try loader.close() catch (e:Dynamic) {}
		loader = null;
	}

	// ============================================================
	//  工具
	// ============================================================

	static function applyMirror(template:String, url:String):String
	{
		if (template == null) return null;
		var value:String = template.trim();
		if (value.length < 1) return null;
		if (value.indexOf('{url}') >= 0) return value.split('{url}').join(url);
		return value + url;
	}

	static function ensureParent(path:String):Void
	{
		#if sys
		var dir:String = haxe.io.Path.directory(path);
		if (dir != null && dir.length > 0 && !FileSystem.exists(dir)) FileSystem.createDirectory(dir);
		#end
	}
}
