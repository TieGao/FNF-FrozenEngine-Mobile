package options.psychoptions;

import states.MainMenuState;
import backend.StageData;

class PsychOptionsState extends MusicBeatState
{
	var options:Array<String> = [
		'Note Colors',
		'Note HSV Colors',
		'Controls',
		'Adjust Delay and Combo',
		'Graphics',
		'Visuals',
		'Gameplay'
		#if TRANSLATIONS_ALLOWED , 'Language' #end,
	];
	private var grpOptions:FlxTypedGroup<Alphabet>;
	private static var curSelected:Int = 0;
	public static var menuBG:FlxSprite;
	public static var onPlayState:Bool = false;

	function openSelectedSubstate(label:String) {
		switch(label)
		{
			case 'Note Colors':
				openSubState(new options.psychoptions.NotesColorSubState());
			case 'Note HSV Colors':
				openSubState(new options.psychoptions.NotesHSVSubState());
			case 'Controls':
				openSubState(new options.psychoptions.ControlsSubState());
			case 'Graphics':
				openSubState(new options.psychoptions.GraphicsSettingsSubState());
			case 'Visuals':
				openSubState(new options.psychoptions.VisualsSettingsSubState());
			case 'Gameplay':
				openSubState(new options.GameplaySettingsSubState());
			case 'Adjust Delay and Combo':
				MusicBeatState.switchState(new options.NoteOffsetState());
			case 'Language':
				openSubState(new options.psychoptions.LanguageSubState());
		}
	}

	var selectorLeft:Alphabet;
	var selectorRight:Alphabet;

	override function create()
	{
		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Options Menu", null);
		#end

		var bg:FlxSprite = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.color = 0xFFea71fd;
		bg.updateHitbox();

		bg.screenCenter();
		add(bg);

		grpOptions = new FlxTypedGroup<Alphabet>();
		add(grpOptions);

		for (num => option in options)
		{
			var optionText:Alphabet = new Alphabet(0, 0, Language.getPhrase('options_$option', option), true);
			optionText.screenCenter();
			optionText.y += (92 * (num - (options.length / 2))) + 45;
			grpOptions.add(optionText);
		}

		selectorLeft = new Alphabet(0, 0, '>', true);
		add(selectorLeft);
		selectorRight = new Alphabet(0, 0, '<', true);
		add(selectorRight);

		changeSelection();
		ClientPrefs.saveSettings();

		// 原生设置菜单的触摸板：Psych Mobile 的基础逻辑，双端都放（桌面也一样）。
		// A/B 会自动并进 Controls.justPressed('accept' / 'back')（见 ClientPrefs.mobileBinds），
		// 上下也会并进 UI_UP_P / UI_DOWN_P，所以下面的键盘逻辑不用再单独判触摸。
		addTouchPad('UP_DOWN', 'A_B');

		super.create();
	}

	override function closeSubState()
	{
		super.closeSubState();
		ClientPrefs.saveSettings();
		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Options Menu", null);
		#end
	}

	override function update(elapsed:Float) {
    super.update(elapsed);
    FlxG.mouse.visible = true;

	  #if !mobile
    if (FlxG.mouse.justPressedRight)
    {
        FlxG.sound.play(Paths.sound('cancelMenu'));
        if(onPlayState)
        {
            StageData.loadDirectory(PlayState.SONG);
            LoadingState.loadAndSwitchState(new PlayState());
            FlxG.sound.music.volume = 0;
        }
        else MusicBeatState.switchState(new MainMenuState());
        return;
    }
    #end
    
    // 键盘控制
    if (controls.UI_UP_P)
        changeSelection(-1);
    if (controls.UI_DOWN_P)
        changeSelection(1);

    if (controls.BACK || FlxG.mouse.justPressedRight)
    {
        FlxG.sound.play(Paths.sound('cancelMenu'));
        if(onPlayState)
        {
            StageData.loadDirectory(PlayState.SONG);
            LoadingState.loadAndSwitchState(new PlayState());
            FlxG.sound.music.volume = 0;
        }
        else MusicBeatState.switchState(new MainMenuState());
        return;
    }
    else if (controls.ACCEPT) openSelectedSubstate(options[curSelected]);
    
    // 指针点击（鼠标 / 触摸）：点哪个直接进哪个
    //
    // 旧实现只认 FlxG.mouse 且整段裹在 #if !mobile 里 —— 安卓上点选项毫无反应。
    // pointerJustPressed / pointerOverlaps 同时查鼠标与触摸，并排除触摸板按钮
    // 占用的那部分（否则按上下键会顺手把指针下面那一项也点开）。
    if (TouchUtil.pointerJustPressed(touchPad))
    {
        for (i in 0...grpOptions.length)
        {
            var optionText = grpOptions.members[i];
            if (optionText == null) continue;

            if (TouchUtil.pointerOverlaps(optionText, touchPad))
            {
                FlxG.sound.play(Paths.sound('confirmMenu'));
                openSelectedSubstate(options[i]);
                break;
            }
        }
    }
    
    // 鼠标支持
    #if !mobile
    // 鼠标滚轮支持
    if (FlxG.mouse.wheel != 0)
    {
        if (FlxG.mouse.wheel > 0)
        {
            changeSelection(-1);
        }
        else if (FlxG.mouse.wheel < 0)
        {
            changeSelection(1);
        }
    }
    
    // 修复悬停效果
    var hoveredIndex = -1;
    for (i in 0...grpOptions.length)
    {
        var optionText = grpOptions.members[i];
        if (optionText != null && FlxG.mouse.overlaps(optionText))
        {
            hoveredIndex = i;
            break;
        }
    }
    
    // 更新所有选项的透明度
    for (i in 0...grpOptions.length)
    {
        var optionText = grpOptions.members[i];
        if (optionText != null)
        {
            if (i == curSelected)
            {
                // 当前选中项：完全可见
                optionText.alpha = 1;
            }
            else if (i == hoveredIndex)
            {
                // 鼠标悬停项：半透明
                optionText.alpha = 0.8;
            }
            else
            {
                // 其他项：更透明
                optionText.alpha = 0.6;
            }
        }
    }
    #end
}
	
	function changeSelection(change:Int = 0)
	{
		curSelected = FlxMath.wrap(curSelected + change, 0, options.length - 1);

		for (num => item in grpOptions.members)
		{
			item.targetY = num - curSelected;
			item.alpha = 0.6;
			if (item.targetY == 0)
			{
				item.alpha = 1;
				selectorLeft.x = item.x - 63;
				selectorLeft.y = item.y;
				selectorRight.x = item.x + item.width + 15;
				selectorRight.y = item.y;
			}
		}
		FlxG.sound.play(Paths.sound('scrollMenu'));
	}

	override function destroy()
	{
		ClientPrefs.loadPrefs();
		super.destroy();
	}
}