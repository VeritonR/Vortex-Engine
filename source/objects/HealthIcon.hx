package objects;

class HealthIcon extends FlxSprite
{
	public var sprTracker:FlxSprite;
	private var isPlayer:Bool = false;
	private var char:String = '';
	public var hasWinningIcon:Bool = false;
	public var isAnimated:Bool = false;

	/**
	 * The icon's size when it isn't bopping. 1 for the usual ones; an animated icon is made 150 pixels on its longer side, like V-Slice
	 * does (`HealthIcon.snapToTargetSize()`): their spritesheets can be of any size (the MCM mod's "SquidClone4" is 350x450).
	 */
	public var baseScale:Float = 1;

	/**
	 * The icons of the V-Slice characters of the song, by their name: V-Slice makes every icon 150 pixels wide (times the scale of the
	 * character's `healthIcon`), and its pixel ones are 32x32 frames, which Psych showed at that size. Psych's icons are shown as they are.
	 * Emptied when a song starts, so an icon of the same name in a Psych mod isn't changed by it.
	 */
	public static var vsliceIcons:Map<String, {isPixel:Bool, scale:Float}> = [];

	// (V-Slice's: the most health there can be, which scripts subtract the health from for the other side's icon, and where the icons
	// start to look like they're winning or losing)
	public static final MAXIMUM_HEALTH:Float = 2;
	public static final WINNING_THRESHOLD:Float = 0.8 * 2;
	public static final LOSING_THRESHOLD:Float = 0.2 * 2;
	public static final HEALTH_ICON_SIZE:Int = 150;

	/**
	 * Steps between each time the icon bops on the song (V-Slice's: 4 is every beat, 0 never). A script that makes the icons bounce its
	 * own way sets 0: the song stops making it bigger, and stops bringing it back to its size too.
	 */
	public var bopEvery:Int = 4;

	/**
	 * The icon's size, times its usual one (V-Slice's: 1 is 150 pixels). It's given to the icon by `snapToTargetSize()`, and the song
	 * brings the icon back to it after each bop.
	 */
	public var size:FlxPoint = FlxPoint.get(1, 1);

	/**
	 * The scale the icon rests at: its own (`baseScale`) times `size`.
	 */
	public var targetScale(get, never):Float;
	function get_targetScale():Float return baseScale * ((size != null) ? size.x : 1);

	/**
	 * Gives the icon its size right away, without the song bringing it there little by little (V-Slice's).
	 */
	public function snapToTargetSize():Void
	{
		var sx:Float = baseScale * ((size != null) ? size.x : 1);
		var sy:Float = baseScale * ((size != null) ? size.y : 1);
		scale.set(sx, sy);
		updateHitbox();
	}

	override function destroy()
	{
		ownPlace.remove(this);
		size = flixel.util.FlxDestroyUtil.put(size);
		super.destroy();
	}

	/**
	 * If it puts itself by the health bar (V-Slice's icons, see `funkin.play.components.HealthIcon`): the song places its own two,
	 * these place themselves, the ones a script made too (a second icon on the player's side), with `updatePosition()`.
	 */
	public var positionsItself(default, null):Bool = false;
	static var ownPlace:Array<HealthIcon> = [];

	function placesItself():Void
	{
		positionsItself = true;
		ownPlace.push(this);
	}

	/**
	 * Puts the icons that place themselves by the health bar (see `positionsItself`), where the song puts its own: on V-Slice each
	 * one does it as it updates, before the scripts' `onUpdate` (see `states.PlayState.updateIconsPosition()`).
	 */
	public static function placeOwnIcons():Void
	{
		if(ownPlace.length == 0) return;
		for (icon in ownPlace.copy())
			if(icon.exists) icon.updatePosition();
	}

	/**
	 * If it's on the player's side (for where it's placed and which way it turns on a bop).
	 */
	function onPlayerSide():Bool return isPlayer;

	public static function useVSliceSize(icon:String, isPixel:Bool, scale:Float):Void
	{
		if(icon == null) return;
		vsliceIcons.set(icon, {isPixel: isPixel, scale: (scale > 0) ? scale : 1});
	}

	public function new(char:String = 'face', isPlayer:Bool = false, ?allowGPU:Bool = false)
	{
		super();
		this.isPlayer = isPlayer;
		changeIcon(char, allowGPU);
		scrollFactor.set();
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (sprTracker != null)
			setPosition(sprTracker.x + sprTracker.width + 12, sprTracker.y - 30);
	}

	/**
	 * Its size on a menu, times its usual one: what sets `scale` by itself showed an animated icon by the size of its spritesheet and a
	 * V-Slice pixel one tiny (see `baseScale`).
	 */
	public function setMenuScale(value:Float):Void
	{
		scale.set(value * baseScale, value * baseScale);
	}

	private var iconOffsets:Array<Float> = [0, 0];

	/**
	 * Where each icon was found ("icons/name", "icons/icon-name" or the face) and if it has an .xml, by its mod and name, while a
	 * menu showing a lot of them keeps it (the V-Slice Freeplay, from when it's made until it's closed): the files were looked for
	 * again for each song it showed, on each mod, and on phones looking for a file that isn't there is slow. Null otherwise.
	 */
	public static var foundIcons:Map<String, {name:String, animated:Bool}> = null;

	// (kept where they can be read by default: they're small, and scripts take their colors from their pixels, like the health bars
	// of V-Slice mods do. Only on the graphics card those can't be read)
	/**
	 * The icon of a character the song doesn't have (see `Character.absent`): not drawn until it's given another one's.
	 */
	public var absent:Bool = false;

	override public function draw():Void
	{
		if(!absent) super.draw();
	}

	public function changeIcon(char:String, ?allowGPU:Bool = false) {
		if(this.char != char) {
			absent = false;
			var name:String = 'icons/' + char;
			var key:String = (foundIcons != null) ? Mods.currentModDirectory + ':' + char : null;
			var found = (key != null) ? foundIcons.get(key) : null;
			if(found != null)
			{
				name = found.name;
				isAnimated = found.animated;
			}
			else
			{
				if(!Paths.fileExists('images/' + name + '.png', IMAGE)) name = 'icons/icon-' + char; //Older versions of psych engine's support
				if(!Paths.fileExists('images/' + name + '.png', IMAGE)) name = 'icons/icon-face'; //Prevents crash from missing icon
				isAnimated = Paths.fileExists('images/' + name + '.xml', TEXT);
			}
			
			var graphic = Paths.image(name, null, allowGPU);
			if(found == null)
			{
				if(isAnimated && !isXmlOf(name, graphic)) isAnimated = false;
				if(key != null) foundIcons.set(key, {name: name, animated: isAnimated});
			}
			
			vsliceAnimated = false;
			if (isAnimated)
			{
				frames = Paths.getSparrowAtlas(name, null, allowGPU);
				addLook('normal');

				// V-Slice's own (`HealthIcon.loadAnimationNew()`): "idle", "winning", "losing" and the ones that go between them, for a
				// V-Slice character's icon or on a V-Slice mod. The whole spritesheet was shown, cut like an icon of 2 frames
				if (!animation.exists('normal') && isVSliceIcon(char))
				{
					animation.addByPrefix('idle', 'idle', 24, true, isPlayer);
					if (animation.exists('idle'))
					{
						vsliceAnimated = true;
						animation.addByPrefix('winning', 'winning', 24, true, isPlayer);
						animation.addByPrefix('losing', 'losing', 24, true, isPlayer);
						for (between in ['toWinning', 'toLosing', 'fromWinning', 'fromLosing'])
							animation.addByPrefix(between, between, 24, false, isPlayer);
					}
				}

				// (only the ones made the way Vortex's are, with a "normal" animation: mods made for Psych have an .xml of their own
				// there for scripts that animate the icons themselves, reading this one's frame like Psych has it - Gorefield's)
				if (!animation.exists('normal') && !vsliceAnimated) isAnimated = false;
			}

			if (isAnimated)
			{
				if (!vsliceAnimated)
				{
					addLook('losing');
					addLook('winning');
				}

				animation.play(vsliceAnimated ? 'idle' : 'normal');
				this.char = char;
				hasWinningIcon = animation.exists('winning');

				iconOffsets[0] = 0;
				iconOffsets[1] = 0;
				var longest:Float = Math.max(frameWidth, frameHeight);
				// (V-Slice's are 150 pixels times the scale of the character's `healthIcon` on their longer side)
				var vsliceScale:Float = (vsliceAnimated && vsliceIcons.exists(char)) ? vsliceIcons.get(char).scale : 1;
				baseScale = (longest > 0) ? 150 * vsliceScale / longest : 1;
				scale.set(baseScale, baseScale);
				updateHitbox();
				
				if(char.endsWith('-pixel')) antialiasing = false;
				else antialiasing = ClientPrefs.data.antialiasing;
			}
			// (a V-Slice pixel icon, 32x32 frames, also where no character said so: the online song list, Freeplay, a script's. Psych's
			// are 150 pixels tall, and at their own size these were tiny)
			else if((vsliceIcons.exists(char) || (graphic.height > 0 && graphic.height <= 32 && graphic.width % graphic.height == 0)) && graphic.height > 0)
			{
				// V-Slice's size (see `vsliceIcons`): square frames side by side, the whole icon 150 pixels wide times its scale
				var vslice = vsliceIcons.exists(char) ? vsliceIcons.get(char) : {isPixel: true, scale: 1.0};
				var frameSize:Int = graphic.height;
				loadGraphic(graphic, true, frameSize, frameSize);
				baseScale = 150 * vslice.scale / frameSize;
				scale.set(baseScale, baseScale);
				// (centered in its box, like flixel does with a scaled sprite)
				iconOffsets[0] = -0.5 * (frameWidth * baseScale - frameWidth);
				iconOffsets[1] = -0.5 * (frameHeight * baseScale - frameHeight);
				updateHitbox();

				animation.add(char, [for(i in 0...frames.frames.length) i], 0, false, isPlayer);
				animation.play(char);
				this.char = char;

				hasWinningIcon = (frames.frames.length >= 3);
				antialiasing = (vslice.isPixel || char.endsWith('-pixel')) ? false : ClientPrefs.data.antialiasing;
			}
			else
			{

				var iSize:Float = Math.round(graphic.width / graphic.height);
				baseScale = 1;
				scale.set(1, 1);
				loadGraphic(graphic, true, Math.floor(graphic.width / iSize), Math.floor(graphic.height));
				iconOffsets[0] = (width - 150) / iSize;
				iconOffsets[1] = (height - 150) / iSize;
				updateHitbox();

				animation.add(char, [for(i in 0...frames.frames.length) i], 0, false, isPlayer);
				animation.play(char);
				this.char = char;

				hasWinningIcon = (frames.frames.length >= 3);

				if(char.endsWith('-pixel'))
					antialiasing = false;
				else
					antialiasing = ClientPrefs.data.antialiasing;
			}
		}
	}

	/**
	 * Adds one of the animations of an animated icon, its frames in the order of their number wherever it is in the name: programs that
	 * keep the names of the pictures ("normal_1", "normal_2.png"...) had them in the order of the .xml (1, 10, 11, 2...), as flixel only
	 * reads a number right after the prefix.
	 */
	function addLook(name:String):Void
	{
		var number:EReg = ~/[0-9]+/;
		var found:Array<{index:Int, order:Int}> = [];
		for (i => frame in frames.frames)
			if(frame.name != null && frame.name.startsWith(name))
				found.push({index: i, order: number.match(frame.name.substr(name.length)) ? Std.parseInt(number.matched(0)) : 0});
		if(found.length == 0) return;

		haxe.ds.ArraySort.sort(found, function(a, b) return a.order - b.order);
		animation.add(name, [for (frame in found) frame.index], 24, true, isPlayer);
	}

	/**
	 * If the .xml found for an icon is of that picture. Each file is looked for on its own, so a mod's plain icon got the .xml another
	 * mod has for an animated icon of the same name, and was cut by it. One from another folder is only used when its frames are inside
	 * of the picture (a mod that gives another mod's animated icon a new look has only the picture).
	 */
	static function isXmlOf(name:String, graphic:flixel.graphics.FlxGraphic):Bool
	{
		if(graphic == null) return true;
		#if MODS_ALLOWED
		var folder:String = haxe.io.Path.directory(Paths.modsXml(name));
		if(folder == haxe.io.Path.directory(Paths.modsImages(name))) return true;
		#end
		try
		{
			var xml:String = Paths.getTextFromFile('images/$name.xml');
			if(xml == null) return true;
			for (frame in Xml.parse(xml).firstElement().elementsNamed('SubTexture'))
			{
				if(Std.parseFloat(frame.get('x')) + Std.parseFloat(frame.get('width')) > graphic.width
					|| Std.parseFloat(frame.get('y')) + Std.parseFloat(frame.get('height')) > graphic.height) return false;
			}
		}
		catch(e:Dynamic) {}
		return true;
	}

	/**
	 * If it's an animated icon of V-Slice's kind ("idle", "winning", "losing"...): it goes from one to another like on V-Slice.
	 */
	public var vsliceAnimated(default, null):Bool = false;

	static function isVSliceIcon(char:String):Bool
	{
		if (vsliceIcons.exists(char)) return true;
		#if MODS_ALLOWED
		return backend.PolymodCompat.isPolymod(Mods.currentModDirectory);
		#else
		return false;
		#end
	}

	public var autoAdjustOffset:Bool = true;
	override function updateHitbox()
	{
		super.updateHitbox();
		// (an animated one is centered in its box by flixel itself: it's scaled down to fit, see baseScale)
		if(autoAdjustOffset && !isAnimated)
		{
			offset.x = iconOffsets[0];
			offset.y = iconOffsets[1];
		}
		// (V-Slice's: how far from its place scripts and the character's data put it, see `configure()`)
		if(iconOffset != null) offset.add(iconOffset.x, iconOffset.y);
	}

	public function getCharacter():String {
		return char;
	}

	// The names V-Slice scripts know these by

	/**
	 * If the icon is placed (and made bigger on the beat) by the game. V-Slice scripts turn it off to put the icons somewhere else.
	 */
	public var autoUpdate:Bool = true;

	/**
	 * If it's pixel art: no smoothing (V-Slice's).
	 */
	public var isPixel(default, set):Bool = false;
	function set_isPixel(value:Bool):Bool
	{
		antialiasing = !value && ClientPrefs.data.antialiasing;
		return isPixel = value;
	}

	// (V-Slice's: what its icons are turned by while bopping, the tween of the bop and how far the icon is moved from its place. Scripts
	// read and set them; the engine's icons bop and are placed their own way)
	public var bopAngle:Float = 0.0;
	public var bopTween:FlxTween = null;
	public var iconOffset:FlxPoint = FlxPoint.get();

	/**
	 * The old Boyfriend icon, or back to the player's own (V-Slice's 9 key on Week 1).
	 */
	public function toggleOldIcon():Void
	{
		var game:states.PlayState = states.PlayState.instance;
		if(char == 'bf-old')
		{
			var own:String = (game != null && game.boyfriend != null) ? game.boyfriend.healthIcon : 'bf';
			changeIcon(own);
		}
		else changeIcon('bf-old');
	}

	public var characterId(get, set):String;
	function get_characterId():String return char;
	function set_characterId(value:String):String
	{
		if(value != null && value != char) changeIcon(value);
		return value;
	}

	/**
	 * V-Slice's: shows the icon of that character, the default one if it's null (scripts set `characterId` and call this to change
	 * an icon in the middle of a song, by how well it's going). Setting `characterId` here already did it.
	 */
	public function loadCharacter(charId:String):Void
	{
		changeIcon((charId != null) ? charId : 'face');
	}

	/**
	 * Gives the icon the one of a character's data (V-Slice's `HealthIcon.configure()`: `{id, scale, isPixel, flipX, offsets}`),
	 * what scripts use to change an icon in the middle of a song. Null is the default icon.
	 */
	public function configure(data:Dynamic):Void
	{
		var id:String = (data != null && data.id != null) ? Std.string(data.id) : 'face';
		var scale:Float = (data != null && data.scale != null) ? data.scale : 1;
		useVSliceSize(id, data != null && data.isPixel == true, scale);
		char = ''; //(made again even if it's the same name: its size may have changed)
		changeIcon(id);
		// (the player's faces the other way already, its animations are made flipped: the data's flipX turns it again)
		flipX = (data != null && data.flipX == true);
		// (like V-Slice: how far it's moved from its place, which `updateHitbox()` adds to the offset)
		var offsets:Array<Dynamic> = (data != null) ? data.offsets : null;
		if(iconOffset != null)
		{
			if(offsets != null && offsets.length == 2) iconOffset.set(offsets[0], offsets[1]);
			else iconOffset.set(0, 0);
		}
		updateHitbox();
		updatePosition();
	}

	/**
	 * Shows the icon for an amount of health, from 0 to 2: losing when it's low, winning when it's high (for the icons that have one).
	 */
	/**
	 * V-Slice's: puts the icon on the health bar again, where the song keeps it (`autoUpdate`).
	 */
	public function updatePosition():Void
	{
		var game:states.PlayState = states.PlayState.instance;
		if(!autoUpdate || game == null || game.healthBar == null) return;
		if(!positionsItself)
		{
			game.updateIconsPosition();
			return;
		}

		// (where the song puts its own, see `states.PlayState.updateIconsPosition()`)
		var bop:Float = (targetScale != 0) ? scale.x / targetScale : 1;
		var player:Bool = onPlayerSide();
		if(player) x = game.healthBar.barCenter + (HEALTH_ICON_SIZE * bop - HEALTH_ICON_SIZE) / 2 - 26;
		else x = game.healthBar.barCenter - (HEALTH_ICON_SIZE * bop) / 2 - 26 * 2;
		y = game.healthBar.y - HEALTH_ICON_SIZE / 2;
		// (the song shows how it's going on its own two; the ones of a script are shown here, like V-Slice's)
		if(this != game.iconP1 && this != game.iconP2) updateHealthIcon(player ? game.health : MAXIMUM_HEALTH - game.health);
	}

	/**
	 * V-Slice's icons are by the health bar's height all the time, not just when the song starts: a script that moves the bar moves
	 * them too. And they're placed by the size they have, which is another one when a script gave them a picture of its own.
	 */
	public function followVSliceBar(bar:Bar, player:Bool):Void
	{
		if(!autoUpdate || positionsItself) return;
		if(!animatedByScript())
		{
			y = bar.y - HEALTH_ICON_SIZE / 2;
			return;
		}

		// (its size without the bop, which makes it grow from its middle here)
		var bop:Float = (bopEvery != 0 && targetScale != 0) ? scale.x / targetScale : 1;
		var restWidth:Float = width / bop;
		var grown:Float = restWidth * (bop - 1) / 2;
		x = player ? bar.barCenter - 26 + grown : bar.barCenter + 26 - restWidth - grown;
		y = bar.y - height / bop / 2;
	}

	/**
	 * V-Slice's: a bop, on the steps it bops on (`bopEvery`). The song bops the icons by itself: this is for scripts that bop one
	 * of their own.
	 */
	public function onStepHit(curStep:Int):Void
	{
		if(bopEvery == 0 || curStep % bopEvery != 0) return;
		scale.set(1.2 * targetScale, 1.2 * targetScale);
		updateHitbox();
		angle += bopAngle * (onPlayerSide() ? 1 : -1);
		updatePosition();
	}

	public function updateHealthIcon(health:Float):Void
	{
		updateIconAnim(health * 50);
	}
	
	/**
	 * Shows one of the icon's looks by its name, like V-Slice's icons: "idle", "losing" or "winning" (and any other an animated icon has).
	 */
	public function playAnimation(name:String, ?fallback:Dynamic, restart:Dynamic = false):Void
	{
		// (V-Slice's is `(name, fallback, restart)`: the one to play when the icon has no `name`. An older call of the engine's own
		// gave `(name, restart)`)
		if(Std.isOfType(fallback, Bool))
		{
			restart = fallback;
			fallback = null;
		}
		if(fallback != null && !hasLook(name) && hasLook(fallback)) name = fallback;
		restart = (restart == true);
		if(!vsliceAnimated && animatedByScript())
		{
			if(animation.exists(name)) animation.play(name, restart);
			return;
		}
		if(isAnimated)
		{
			var anim:String = (name == 'idle') ? 'normal' : name;
			if(!animation.exists(anim)) anim = name;
			if(animation.exists(anim)) animation.play(anim, restart);
			return;
		}
		if(animation.curAnim == null) return;

		animation.curAnim.curFrame = switch(name)
		{
			case 'losing', 'toLosing': 1;
			case 'winning', 'toWinning': hasWinningIcon ? 2 : 0;
			default: 0;
		}
	}

	// If the icon has a look of that name (see `playAnimation()`)
	function hasLook(name:String):Bool
	{
		if(name == null) return false;
		if(isAnimated || (!vsliceAnimated && animatedByScript())) return animation.exists(name) || (name == 'idle' && animation.exists('normal'));
		return switch(name)
		{
			case 'idle', 'losing', 'toLosing': true;
			case 'winning', 'toWinning': hasWinningIcon;
			default: false;
		}
	}

	/**
	 * If a V-Slice script gave the icon another picture with animations named like V-Slice's ("idle", "losing"...) over the one it had:
	 * V-Slice plays them by itself, the script only adds them. Nothing did here, and the first frame of the whole spritesheet was shown.
	 */
	function animatedByScript():Bool
	{
		if(animation.exists(isAnimated ? 'normal' : char) || !animation.exists('idle')) return false;
		// (a Psych mod's script animates it by itself, with names of its own)
		return (states.PlayState.instance != null && states.PlayState.SONG != null && states.PlayState.SONG.vslice != null) || isVSliceIcon(char);
	}

	public function updateIconAnim(healthPercent:Float)
	{
		if (vsliceAnimated || animatedByScript())
		{
			vsliceState(healthPercent / 50);
			return;
		}
		if (isAnimated)
		{
			// not every animated icon has all 3 animations, fall back to "normal" instead of spamming warnings every frame
			var anim:String = 'normal';
			if (healthPercent < 20) anim = 'losing';
			else if (healthPercent > 80 && hasWinningIcon) anim = 'winning';

			if (!animation.exists(anim)) anim = 'normal';
			if (animation.exists(anim)) animation.play(anim);
		}
		else if (animation.curAnim != null)
		{
			if (healthPercent < 20)
				animation.curAnim.curFrame = 1;
			else if (healthPercent > 80 && hasWinningIcon)
				animation.curAnim.curFrame = 2;
			else
				animation.curAnim.curFrame = 0;
		}
	}

	// V-Slice's `HealthIcon.updateHealthIcon()`: the animation playing says where the icon is, and the ones between two go on to the
	// next when they're over
	function vsliceState(health:Float):Void
	{
		var current:String = (animation.curAnim != null) ? animation.curAnim.name : '';
		var over:Bool = animation.curAnim == null || animation.curAnim.finished;
		switch (current)
		{
			case 'idle':
				if (health < LOSING_THRESHOLD) playVSlice('toLosing', 'losing');
				else if (health > WINNING_THRESHOLD) playVSlice('toWinning', 'winning');
				else playVSlice('idle');
			case 'winning':
				if (health < WINNING_THRESHOLD) playVSlice('fromWinning', 'idle');
				else playVSlice('winning', 'idle');
			case 'losing':
				if (health > LOSING_THRESHOLD) playVSlice('fromLosing', 'idle');
				else playVSlice('losing', 'idle');
			case 'toLosing':
				if (over) playVSlice('losing', 'idle');
			case 'toWinning':
				if (over) playVSlice('winning', 'idle');
			case 'fromLosing' | 'fromWinning':
				if (over) playVSlice('idle');
			default:
				playVSlice('idle');
		}
	}

	function playVSlice(name:String, ?fallback:String):Void
	{
		if (animation.exists(name)) animation.play(name);
		else if (fallback != null && animation.exists(fallback)) animation.play(fallback);
	}
}