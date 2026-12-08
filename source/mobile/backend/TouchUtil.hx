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

import flixel.FlxObject;
import flixel.input.touch.FlxTouch;
import mobile.input.MobileInputManager;
import mobile.objects.TouchButton;

/**
 * ...
 * @author: Karim Akra
 */
class TouchUtil
{
	public static var pressed(get, never):Bool;
	public static var justPressed(get, never):Bool;
	public static var justReleased(get, never):Bool;
	public static var released(get, never):Bool;
	public static var touch(get, never):FlxTouch;

	public static function overlaps(object:FlxObject, ?camera:FlxCamera):Bool
	{
		for (touch in FlxG.touches.list)
			if (touch.overlaps(object, camera ?? object.camera))
				return true;

		return false;
	}

	public static function overlapsComplex(object:FlxObject, ?camera:FlxCamera):Bool
	{
		if (camera == null)
			for (camera in object.cameras)
				for (touch in FlxG.touches.list)
					@:privateAccess
					if (object.overlapsPoint(touch.getWorldPosition(camera, object._point), true, camera))
						return true;
		else
			@:privateAccess
			if (object.overlapsPoint(touch.getWorldPosition(camera, object._point), true, camera))
				return true;

		return false;
	}

	@:noCompletion
	private static function get_pressed():Bool
	{
		for (touch in FlxG.touches.list)
			if (touch.pressed)
				return true;

		return false;
	}

	@:noCompletion
	private static function get_justPressed():Bool
	{
		for (touch in FlxG.touches.list)
			if (touch.justPressed)
				return true;

		return false;
	}

	@:noCompletion
	private static function get_justReleased():Bool
	{
		for (touch in FlxG.touches.list)
			if (touch.justReleased)
				return true;

		return false;
	}

	@:noCompletion
	private static function get_released():Bool
	{
		for (touch in FlxG.touches.list)
			if (touch.released)
				return true;

		return false;
	}

	@:noCompletion
	private static function get_touch():FlxTouch
	{
		for (touch in FlxG.touches.list)
			if (touch != null)
				return touch;

		return FlxG.touches.getFirst();
	}

	// ==================================================================
	// 指针点击（鼠标 / 触摸统一）
	//
	// 背景：Psych 原生设置那几页（OptionsState / BaseOptionsMenu）的点击原本是主版按
	// `FlxG.mouse` 写的，同步到移动版时被 `#if !mobile` 整段裁掉 —— 安卓上点选项没反应。
	// 但直接把那段放开也不够稳：
	//   · Android 有没有把触摸合成成鼠标事件取决于 SDL hint，不能拿它当唯一来源；
	//   · Win 平板 / Win on ARM64 也有触摸屏，按编译目标写死同样会漏一边。
	// 所以两路都查。再叠加一层：触摸板按钮（A/B/方向键）自己已经消费了那根手指，
	// 同一帧 FlxG.mouse 也会落在按钮上 —— 不排掉就会出现「按返回顺手把下面那行也选了」。
	// ==================================================================

	/** 本帧是否有指针按下（鼠标或触摸），已排除落在触摸板按钮上的那部分。 */
	public static function pointerJustPressed(?pad:MobileInputManager):Bool
	{
		if (FlxG.mouse.justPressed && !mouseOnPad(pad))
			return true;

		for (touch in FlxG.touches.list)
			if (touch != null && touch.justPressed && !touchOnPad(touch, pad))
				return true;

		return false;
	}

	/** 指针当下是否压着某个对象（鼠标或触摸），已排除触摸板按钮。 */
	public static function pointerOverlaps(object:FlxObject, ?pad:MobileInputManager, ?camera:FlxCamera):Bool
	{
		if (object == null || !object.exists)
			return false;

		if (FlxG.mouse.pressed && !mouseOnPad(pad) && FlxG.mouse.overlaps(object, camera))
			return true;

		for (touch in FlxG.touches.list)
			if (touch != null && (touch.pressed || touch.justReleased) && !touchOnPad(touch, pad) && touch.overlaps(object, camera))
				return true;

		return false;
	}

	/** 触摸板按钮此刻是否被按住（用来让列表拖拽让路，别一边按方向键一边滚列表）。 */
	public static function padBusy(?pad:MobileInputManager):Bool
	{
		if (pad == null)
			return false;

		if (FlxG.mouse.pressed && mouseOnPad(pad))
			return true;

		for (touch in FlxG.touches.list)
			if (touch != null && (touch.pressed || touch.justPressed) && touchOnPad(touch, pad))
				return true;

		return false;
	}

	/** 鼠标指针是否压在触摸板按钮上。 */
	public static function mouseOnPad(?pad:MobileInputManager):Bool
	{
		if (pad == null)
			return false;

		for (button in pad)
			if (button != null && button.exists && button.visible && FlxG.mouse.overlaps(button, button.camera))
				return true;

		return false;
	}

	/** 某根手指是否压在触摸板按钮上。 */
	public static function touchOnPad(touch:FlxTouch, ?pad:MobileInputManager):Bool
	{
		if (pad == null || touch == null)
			return false;

		for (button in pad)
			if (button != null && button.exists && button.visible && touch.overlaps(button, button.camera))
				return true;

		return false;
	}
}