/*
 * Copyright (C) 2025 Mobile Porting Team
 *
 * Permission is hereby granted, free of charge, to any person obtaining a
 * copy of this software and associated documentation files (the "Software"),
 * to deal in the Software without restriction, including without limitation
 * the rights to use, copy, modify, merge, publish, distribute, sublicense,
 * and/or sell copies of the Software, and to permit persons to whom the
 * Software is furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in
 * all copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
 * FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
 * DEALINGS IN THE SOFTWARE.
 */

package mobile.backend;

import flixel.system.scaleModes.BaseScaleMode;

/**
 * ...
 * @author: Karim Akra
 */
class MobileScaleMode extends BaseScaleMode
{
	public static var allowWideScreen(default, set):Bool = true;

	/** 显式画布尺寸（0 = 用 FlxG.initialWidth/Height）。宽屏实时切换时由 Main 传进来。 */
	public var canvasWidth(default, null):Int = 0;
	public var canvasHeight(default, null):Int = 0;
	/** 显式宽屏标记（null = 每帧读 ClientPrefs）。跟着 canvasWidth/Height 一起传，避免画布与开关状态不同源。 */
	public var forcedWide(default, null):Null<Bool> = null;

	public function new(?canvasWidth:Int = 0, ?canvasHeight:Int = 0, ?forcedWide:Null<Bool> = null)
	{
		super();
		this.canvasWidth = canvasWidth;
		this.canvasHeight = canvasHeight;
		this.forcedWide = forcedWide;
	}

	inline function wideMode():Bool
	{
		return forcedWide != null ? forcedWide : (ClientPrefs.data != null && ClientPrefs.data.wideScreen);
	}

	/**
	 * BaseScaleMode 只认 FlxG.initialWidth/Height（那是 FlxGame 启动时按构造参数写死的）。
	 * 运行中切宽屏要换画布，除了改 initialWidth/Height，这里再按显式尺寸铺一遍做双保险。
	 */
	override public function onMeasure(Width:Int, Height:Int):Void
	{
		super.onMeasure(Width, Height);

		if (canvasWidth <= 0 || canvasHeight <= 0) return;
		if (FlxG.width == canvasWidth && FlxG.height == canvasHeight) return;

		@:privateAccess setGlobalSize(canvasWidth, canvasHeight);
		updateGameSize(Width, Height);
		@:privateAccess updateDeviceSize(Width, Height);
		@:privateAccess updateScaleOffset();
		updateGamePosition();
	}

	override function updateGameSize(Width:Int, Height:Int):Void
	{
		if (wideMode() && allowWideScreen)
		{
			super.updateGameSize(Width, Height);
		}
		else
		{
			var ratio:Float = FlxG.width / FlxG.height;
			var realRatio:Float = Width / Height;

			var scaleY:Bool = realRatio < ratio;

			if (scaleY)
			{
				gameSize.x = Width;
				gameSize.y = Math.floor(gameSize.x / ratio);
			}
			else
			{
				gameSize.y = Height;
				gameSize.x = Math.floor(gameSize.y * ratio);
			}
		}
	}

	override function updateGamePosition():Void
	{
		if (wideMode() && allowWideScreen)
			FlxG.game.x = FlxG.game.y = 0;
		else
			super.updateGamePosition();
	}

	@:noCompletion
	private static function set_allowWideScreen(value:Bool):Bool
	{
		allowWideScreen = value;
		FlxG.scaleMode = new MobileScaleMode();
		return value;
	}
}
