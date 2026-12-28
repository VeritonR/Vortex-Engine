package states.editors.content;

import backend.OrderedJson;
import backend.VSliceConvert;

/**
 * The fields of a spritesheet (an image with its .xml) and of its animations, the way V-Slice 0.9 has them for Character Select and
 * Freeplay DJs: `{"assetPath": "...", "renderType": "sparrow", "animations": [{"name", "prefix", "frameRate", "looped", "frameIndices",
 * "offsets", "flipX", "flipY"}], "offsets": [x, y]}`.
 *
 * One animation is shown at a time, picked by its name (the ones the menu plays: "idle", "select"...): its prefix comes from a list of
 * the ones the .xml has, so nothing has to be typed.
 */
class SheetAnimFields
{
	/**
	 * What's edited (a "characterData", or a "freeplayDJ"), given when it's asked for: made only when `make` is true, so a file isn't
	 * given one by just being looked at.
	 */
	public var source:Bool->Dynamic;
	public var roles(default, null):Array<String>;

	/** Called when something that changes how the sprite looks was changed: the editor makes it again. */
	public var onReload:Void->Void = null;
	/** Called with the animation picked on the list, and again after a reload: the editor plays it. */
	public var onPicked:String->Void = null;
	/** Called when only an animation's offsets changed (the sprite moves, it isn't made again). */
	public var onOffset:String->Array<Float>->Void = null;
	/** Called on every change, to tell the file isn't saved. */
	public var onChanged:Void->Void = null;
	/** Where the .xml is looked for, with the mod the sprite is from as the current one. */
	public var withMod:(Void->Void)->Void = null;

	public var assetInput(default, null):PsychUIInputText;
	public var animDropDown(default, null):PsychUIDropDownMenu;
	public var prefixDropDown(default, null):PsychUIDropDownMenu;
	public var fpsStepper(default, null):PsychUINumericStepper;
	public var loopCheck(default, null):PsychUICheckBox;
	public var flipXCheck(default, null):PsychUICheckBox;
	public var flipYCheck(default, null):PsychUICheckBox;
	public var indicesInput(default, null):PsychUIInputText;
	public var offsetX(default, null):PsychUINumericStepper;
	public var offsetY(default, null):PsychUINumericStepper;
	public var globalX(default, null):PsychUINumericStepper;
	public var globalY(default, null):PsychUINumericStepper;
	public var infoText(default, null):FlxText;

	public var prefixes(default, null):Array<String> = [];
	public var selected(default, null):String = null;

	// Everything it put on the tab, to show and hide it
	var parts:Array<FlxSprite> = [];

	public var visible(default, set):Bool = true;
	function set_visible(value:Bool):Bool
	{
		for (part in parts) part.visible = part.active = value;
		return visible = value;
	}

	static inline final NO_PREFIX:String = '(none)';

	/**
	 * @param tab    Where the fields go.
	 * @param y      How far down they start.
	 * @param source What they change (see `source`).
	 * @param roles  The names of the animations the menu plays, in the order they're offered.
	 * @param globals If it has offsets for all of its animations too (a Character Select one; a DJ has its own field for them).
	 * @param asset   If it has a field for the image (a DJ has its own).
	 * @param offsets If it has fields for the offsets of each animation (a DJ's are moved with its preview).
	 */
	public function new(tab:FlxSpriteGroup, y:Float, source:Bool->Dynamic, roles:Array<String>, globals:Bool = true, asset:Bool = true, offsets:Bool = true)
	{
		this.source = source;
		this.roles = roles;
		var owner:Dynamic = source(false);
		function add<T:FlxSprite>(part:T):T
		{
			parts.push(part);
			tab.add(part);
			return part;
		}

		var row:Float = y;
		if(asset)
		{
			add(new FlxText(10, row, 280, 'Image with its .xml (inside "images", no extension):'));
			assetInput = new PsychUIInputText(10, row + 15, 210, (owner != null) ? VSliceConvert.stripLibrary(VSliceConvert.str(owner.assetPath, '')) : '', 8);
			add(new PsychUIButton(230, row + 12, 'Read .xml', function() { readPrefixes(); reload(); }, 60));
			row += 40;
		}

		add(new FlxText(10, row, 0, 'Animation:'));
		add(new FlxText(150, row, 0, 'Prefix in the .xml:'));
		animDropDown = new PsychUIDropDownMenu(10, row + 15, roles, function(_, name:String)
		{
			select(name);
			if(onPicked != null) onPicked(name);
		}, 130);
		prefixDropDown = new PsychUIDropDownMenu(150, row + 15, [NO_PREFIX], function(_, prefix:String) setPrefix(prefix), 140);

		row += 45;
		add(new FlxText(10, row, 0, 'FPS:'));
		fpsStepper = new PsychUINumericStepper(10, row + 15, 1, 24, 1, 120, 0, 60);
		if(offsets)
		{
			add(new FlxText(80, row, 0, 'Offset X:'));
			add(new FlxText(150, row, 0, 'Offset Y:'));
			offsetX = new PsychUINumericStepper(80, row + 15, 1, 0, -9999, 9999, 0, 60);
			offsetY = new PsychUINumericStepper(150, row + 15, 1, 0, -9999, 9999, 0, 60);
		}
		loopCheck = new PsychUICheckBox(220, row + 15, 'Loop', 60);
		flipXCheck = new PsychUICheckBox(300, row + 15, 'Flip X', 60);
		flipYCheck = new PsychUICheckBox(300, row + 40, 'Flip Y', 60);

		row += 40;
		add(new FlxText(10, row, 280, 'Only these frames (optional, "0,1,2,3"):'));
		indicesInput = new PsychUIInputText(10, row + 15, 280, '', 8);

		if(globals)
		{
			row += 40;
			add(new FlxText(10, row, 280, 'Offsets of all of its animations (X, Y):'));
			var global:Array<Float> = (owner != null) ? VSliceConvert.pair(owner.offsets, 0, 0) : [0, 0];
			globalX = new PsychUINumericStepper(10, row + 15, 1, global[0], -9999, 9999, 0, 60);
			globalY = new PsychUINumericStepper(80, row + 15, 1, global[1], -9999, 9999, 0, 60);
		}

		row += 40;
		infoText = new FlxText(10, row, 280, '', 8);
		infoText.wordWrap = true;
		add(infoText);

		// (the fields last, over the texts, and the lists over everything)
		for (stepper in [fpsStepper, offsetX, offsetY, globalX, globalY]) if(stepper != null) add(stepper);
		add(loopCheck);
		add(flipXCheck);
		add(flipYCheck);
		add(indicesInput);
		if(assetInput != null) add(assetInput);
		add(prefixDropDown);
		add(animDropDown);

		if(assetInput != null)
			assetInput.onChange = function(_, text:String)
			{
				source(true).assetPath = text.trim();
				changed();
			}
		fpsStepper.onValueChange = function()
		{
			var anim:Dynamic = current(true);
			anim.frameRate = Std.int(fpsStepper.value);
			changed();
			reload();
		}
		loopCheck.onClick = function()
		{
			var anim:Dynamic = current(true);
			if(loopCheck.checked) anim.looped = true;
			else Reflect.deleteField(anim, 'looped');
			changed();
			reload();
		}
		flipXCheck.onClick = function() setFlip('flipX', flipXCheck.checked);
		flipYCheck.onClick = function() setFlip('flipY', flipYCheck.checked);
		indicesInput.onChange = function(_, text:String)
		{
			var anim:Dynamic = current(true);
			var list:Array<Int> = [];
			for (part in text.split(','))
			{
				var number:Null<Int> = Std.parseInt(part.trim());
				if(number != null) list.push(number);
			}
			if(list.length > 0) anim.frameIndices = list;
			else Reflect.deleteField(anim, 'frameIndices');
			changed();
		}
		if(offsetX != null) offsetX.onValueChange = offsetY.onValueChange = function() setOffset(offsetX.value, offsetY.value);
		if(globalX != null)
			globalX.onValueChange = globalY.onValueChange = function()
			{
				source(true).offsets = [globalX.value, globalY.value];
				changed();
				reload();
			}

		readPrefixes();
		select(roles[0]);
	}

	// ------------------------------------------------------------------------------------------

	/**
	 * The animation with that name on the owner, made (with no prefix yet) when `make` is true and there's none.
	 */
	public function find(name:String, make:Bool = false):Dynamic
	{
		var owner:Dynamic = source(make);
		if(owner == null) return null;
		if(!Std.isOfType(owner.animations, Array))
		{
			if(!make) return null;
			owner.animations = [];
		}
		var list:Array<Dynamic> = owner.animations;
		for (anim in list) if(VSliceConvert.str(anim.name, '') == name) return anim;
		if(!make) return null;
		var anim:Dynamic = OrderedJson.ordered({name: name, prefix: ''}, CharSelectFiles.ANIM_ORDER);
		// (turned like the others: one taken out and picked again on a player made from a Psych character faced the other way)
		for (field in ['flipX', 'flipY'])
			if(list.length > 0 && Lambda.foreach(list, function(other:Dynamic) return Reflect.field(other, field) == true))
				Reflect.setField(anim, field, true);
		list.push(anim);
		return anim;
	}

	inline function current(make:Bool = false):Dynamic
		return find(selected, make);

	public function select(name:String):Void
	{
		if(name == null) return;
		selected = name;
		animDropDown.selectedLabel = name;
		var anim:Dynamic = current();
		var prefix:String = (anim != null) ? VSliceConvert.str(anim.prefix, '') : '';
		prefixDropDown.selectedLabel = (prefix.length > 0 && prefixes.contains(prefix)) ? prefix : NO_PREFIX;
		fpsStepper.value = (anim != null) ? VSliceConvert.num(anim.frameRate, 24) : 24;
		loopCheck.checked = (anim != null && anim.looped == true);
		flipXCheck.checked = (anim != null && anim.flipX == true);
		flipYCheck.checked = (anim != null && anim.flipY == true);
		indicesInput.text = (anim != null && anim.frameIndices != null) ? [for (i in VSliceConvert.list(anim.frameIndices)) Std.string(i)].join(',') : '';
		var offsets:Array<Float> = (anim != null) ? VSliceConvert.pair(anim.offsets, 0, 0) : [0, 0];
		if(offsetX != null)
		{
			offsetX.value = offsets[0];
			offsetY.value = offsets[1];
		}
		describe();
	}

	function setPrefix(prefix:String):Void
	{
		if(prefix == NO_PREFIX)
		{
			// (an animation with no prefix is taken out: the menu doesn't play it)
			var anim:Dynamic = current();
			if(anim != null) (source(false).animations:Array<Dynamic>).remove(anim);
		}
		else current(true).prefix = prefix;
		var picked:Dynamic = current();
		flipXCheck.checked = (picked != null && picked.flipX == true);
		flipYCheck.checked = (picked != null && picked.flipY == true);
		changed();
		reload();
		describe();
	}

	function setFlip(field:String, value:Bool):Void
	{
		var anim:Dynamic = current(true);
		if(value) Reflect.setField(anim, field, true);
		else Reflect.deleteField(anim, field);
		changed();
		reload();
	}

	/**
	 * Moves the animation that's picked, from where it is (the editor's keys).
	 */
	public function moveOffset(x:Float, y:Float):Void
	{
		if(offsetX != null) setOffset(offsetX.value + x, offsetY.value + y);
	}

	function setOffset(x:Float, y:Float):Void
	{
		if(offsetX == null) return;
		offsetX.value = x;
		offsetY.value = y;
		var anim:Dynamic = current(true);
		if(x == 0 && y == 0) Reflect.deleteField(anim, 'offsets');
		else anim.offsets = [x, y];
		changed();
		if(onOffset != null) onOffset(selected, [x, y]);
	}

	/**
	 * Shows what the data has again (after it was changed some other way).
	 */
	public function refresh():Void
	{
		var owner:Dynamic = source(false);
		if(assetInput != null) assetInput.text = (owner != null) ? VSliceConvert.stripLibrary(VSliceConvert.str(owner.assetPath, '')) : '';
		if(globalX != null)
		{
			var global:Array<Float> = (owner != null) ? VSliceConvert.pair(owner.offsets, 0, 0) : [0, 0];
			globalX.value = global[0];
			globalY.value = global[1];
		}
		readPrefixes();
	}

	function assetKey():String
	{
		var owner:Dynamic = source(false);
		return (owner != null) ? VSliceConvert.stripLibrary(VSliceConvert.str(owner.assetPath, '')) : '';
	}

	/**
	 * Reads the .xml of the image again, for its prefixes (the names of its frames without their numbers).
	 */
	public function readPrefixes():Void
	{
		var key:String = assetKey();
		var found:Array<String> = [];
		function read()
		{
			var text:String = (key.length > 0) ? Paths.getTextFromFile('images/$key.xml') : null;
			if(text != null) found = prefixesOf(text);
		}
		if(withMod != null) withMod(read);
		else read();

		prefixes = found;
		prefixDropDown.list = [NO_PREFIX].concat(prefixes);
		if(selected != null) select(selected);
	}

	/**
	 * The prefixes of the frames of a spritesheet's .xml: their names without the number at their end ("idle0003" is "idle"), in order.
	 */
	public static function prefixesOf(xml:String):Array<String>
	{
		var list:Array<String> = [];
		var number:EReg = ~/[0-9]+$/;
		try
		{
			var root:Xml = Xml.parse(xml).firstElement();
			if(root == null) return list;
			for (element in root.elementsNamed('SubTexture'))
			{
				var name:String = element.get('name');
				if(name == null) continue;
				var prefix:String = number.replace(name, '');
				if(prefix.length > 0 && !list.contains(prefix)) list.push(prefix);
			}
		}
		catch(e:Dynamic)
		{
			trace('Could not read the .xml: $e');
		}
		return list;
	}

	function describe():Void
	{
		var key:String = assetKey();
		var anim:Dynamic = current();
		var lines:Array<String> = [];
		if(key.length < 1) lines.push('Write where the image is (for "images/characters/mine.png", "characters/mine"), then "Read .xml".');
		else if(prefixes.length < 1) lines.push('No .xml was found for "$key", or it has no frames.');
		else lines.push('${prefixes.length} prefixes in the .xml.');
		var prefix:String = (anim != null) ? VSliceConvert.str(anim.prefix, '') : '';
		if(prefix.length < 1) lines.push('"$selected" has no prefix: the menu won\'t play it.');
		else if(prefixes.length > 0 && !prefixes.contains(prefix)) lines.push('Its prefix "$prefix" isn\'t in the .xml: pick one on the list.');
		if(offsetX != null) lines.push('Offsets move the animation up and left, like on V-Slice (I/J/K/L in the editor).');
		infoText.text = lines.join('\n');
	}

	function reload():Void
	{
		// (still on the same animation: the editor's preview goes back to "idle", and the next change was made to that one)
		var keep:String = selected;
		if(onReload != null) onReload();
		if(keep == null) return;
		select(keep);
		if(onPicked != null) onPicked(keep);
	}

	function changed():Void
	{
		if(onChanged != null) onChanged();
	}
}
