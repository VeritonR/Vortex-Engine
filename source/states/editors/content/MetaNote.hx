package states.editors.content;

import objects.Note;
import shaders.RGBPalette;
import flixel.util.FlxDestroyUtil;

class MetaNote extends Note
{
	public static var noteTypeTexts:Map<Int, FlxText> = [];
	public var isEvent:Bool = false;
	public var songData:Array<Dynamic>;
	public var sustainSprite:FlxSprite; //(the plain bar, for a note skin with no hold pieces)
	// The hold drawn with the pieces of the note skin, like in the song: the middle stretched to its length, and its end
	public var holdBody(default, null):Note;
	public var holdEnd(default, null):Note;
	var holdFailed:Bool = false;
	var holdLength:Float = 0;
	public var chartY:Float = 0;

	public function new(time:Float, data:Int, songData:Array<Dynamic>)
	{
		super(time, data, null, false, true);
		this.songData = songData;
		this.strumTime = time;
	}

	public function changeNoteData(v:Int)
	{
		this.songData[1] = v;
		this.noteData = v % ChartingState.GRID_COLUMNS_PER_PLAYER;
		this.mustPress = (v < ChartingState.GRID_COLUMNS_PER_PLAYER);
		
		if(!PlayState.isPixelStage)
			loadNoteAnims();
		else
			loadPixelNoteAnims();

		if(Note.globalRgbShaders.contains(rgbShader.parent)) //Is using a default shader
			rgbShader = new RGBShaderReference(this, Note.initializeGlobalRGBShader(noteData));

		animation.play(Note.colArray[this.noteData % Note.colArray.length] + 'Scroll');
		forgetHold(); //(another column: another color)
		updateHitbox();
		if(width > height)
			setGraphicSize(ChartingState.GRID_SIZE);
		else
			setGraphicSize(0, ChartingState.GRID_SIZE);

		updateHitbox();
	}

	public function setStrumTime(v:Float)
	{
		this.songData[0] = v;
		this.strumTime = v;
	}

	var _lastZoom:Float = -1;
	// (`exact`: as long as the chart has it. A chart that was only opened keeps its holds, the half steps are for the ones changed here)
	public function setSustainLength(v:Float, stepCrochet:Float, zoom:Float = 1, exact:Bool = false)
	{
		_lastZoom = zoom;
		if(Math.isNaN(v)) v = 0;
		if(!exact) v = Math.min(Math.round(v / (stepCrochet / 2)) * (stepCrochet / 2), stepCrochet * 128);
		songData[2] = sustainLength = Math.max(v, 0);

		if(sustainLength > 0)
		{
			holdLength = Math.max(ChartingState.GRID_SIZE/4, (Math.round((v * ChartingState.GRID_SIZE + ChartingState.GRID_SIZE) / stepCrochet) * zoom) - ChartingState.GRID_SIZE/2);
			if(sustainSprite == null)
			{
				sustainSprite = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
				sustainSprite.scrollFactor.x = 0;
			}
			sustainSprite.setGraphicSize(8, holdLength);
			sustainSprite.updateHitbox();
		}
	}

	// The two pieces of the hold, with the note skin of the song (made when it's first drawn)
	function makeHold():Void
	{
		if(holdBody != null || holdFailed || isEvent) return;
		var color:String = Note.colArray[shape % Note.colArray.length];
		var keptNext:Note = nextNote;
		try
		{
			var body:Note = new Note(strumTime, noteData, this, true, true);
			var end:Note = new Note(strumTime, noteData, this, true, true);
			nextNote = keptNext; //(the pieces say they come after this note: the editor's notes don't)
			if(body.animation.getByName(color + 'hold') == null || end.animation.getByName(color + 'holdend') == null)
			{
				body.destroy();
				end.destroy();
				holdFailed = true;
				return;
			}
			body.animation.play(color + 'hold', true);
			end.animation.play(color + 'holdend', true);
			for (piece in [body, end])
			{
				piece.flipY = false;
				piece.scrollFactor.x = 0;
				piece.active = false;
				piece.origin.set(0, 0);
				piece.offset.set(0, 0);
			}
			holdBody = body;
			holdEnd = end;
		}
		catch(e:Dynamic)
		{
			nextNote = keptNext;
			holdFailed = true;
		}
	}

	function forgetHold():Void
	{
		holdBody = FlxDestroyUtil.destroy(holdBody);
		holdEnd = FlxDestroyUtil.destroy(holdEnd);
		holdFailed = false;
	}

	// The hold from the middle of the note down, as wide as the note's skin makes it next to the note
	function drawHold():Void
	{
		var size:Float = scale.x; //(the editor's size of the note, which the pieces are drawn at too)
		var centerX:Float = this.x + this.width / 2;
		var top:Float = this.y + this.height / 2;
		var endHeight:Float = Math.min(holdLength, holdEnd.frameHeight * size);
		var bodyHeight:Float = Math.max(0, holdLength - endHeight);

		for (piece in [holdBody, holdEnd])
		{
			piece.cameras = this.cameras;
			piece.alpha = this.alpha;
			piece.color = this.color;
			piece.scrollFactor.y = this.scrollFactor.y;
		}
		if(bodyHeight > 0 && holdBody.frameHeight > 0)
		{
			holdBody.scale.set(size, bodyHeight / holdBody.frameHeight);
			holdBody.x = centerX - holdBody.frameWidth * size / 2;
			holdBody.y = top;
			holdBody.draw();
		}
		if(endHeight > 0 && holdEnd.frameHeight > 0)
		{
			holdEnd.scale.set(size, endHeight / holdEnd.frameHeight);
			holdEnd.x = centerX - holdEnd.frameWidth * size / 2;
			holdEnd.y = top + bodyHeight;
			holdEnd.draw();
		}
	}

	public var hasSustain(get, never):Bool;
	function get_hasSustain() return (!isEvent && sustainLength > 0);

	public function updateSustainToZoom(stepCrochet:Float, zoom:Float = 1)
	{
		if(_lastZoom == zoom) return;
		setSustainLength(sustainLength, stepCrochet, zoom, true);
	}

	// Another BPM: the hold keeps the steps it had
	public function updateSustainToStepCrochet(stepCrochet:Float, oldStepCrochet:Float)
	{
		if(_lastZoom < 0) return;
		setSustainLength((oldStepCrochet > 0) ? sustainLength * stepCrochet / oldStepCrochet : sustainLength, stepCrochet, _lastZoom, true);
	}
	
	var _noteTypeText:FlxText;
	public function findNoteTypeText(num:Int)
	{
		var txt:FlxText = null;
		if(num != 0)
		{
			if(!noteTypeTexts.exists(num))
			{
				txt = new FlxText(0, 0, ChartingState.GRID_SIZE, (num > 0) ? Std.string(num) : '?', 16);
				txt.autoSize = false;
				txt.alignment = CENTER;
				txt.borderStyle = SHADOW;
				txt.shadowOffset.set(2, 2);
				txt.borderColor = FlxColor.BLACK;
				txt.scrollFactor.x = 0;
				noteTypeTexts.set(num, txt);
			}
			else txt = noteTypeTexts.get(num);
		}
		return (_noteTypeText = txt);
	}

	// Who sings it, when it's not the default ones (extra characters, see objects.ExtraCharacter): a little name under it
	public static var singerTexts:Map<String, FlxText> = [];
	var _singerText:FlxText;
	public function setSingerLabel(singers:String)
	{
		_singerText = null;
		if(singers == null || singers.length < 1) return;

		var txt:FlxText = singerTexts.get(singers);
		if(txt == null || !txt.exists)
		{
			txt = new FlxText(0, 0, ChartingState.GRID_SIZE + 20, (singers.length > 8) ? singers.substr(0, 7) + '.' : singers, 9);
			txt.autoSize = false;
			txt.alignment = CENTER;
			txt.color = 0xFFFFE066;
			txt.borderStyle = OUTLINE;
			txt.borderColor = FlxColor.BLACK;
			txt.scrollFactor.x = 0;
			singerTexts.set(singers, txt);
		}
		_singerText = txt;
	}

	override function draw()
	{
		if(sustainLength > 0 && !isEvent && sustainSprite != null && sustainSprite.exists && sustainSprite.visible) makeHold();
		if(holdBody != null && sustainLength > 0 && sustainSprite != null && sustainSprite.visible)
			drawHold();
		else if(sustainSprite != null && sustainSprite.exists && sustainSprite.visible && sustainLength > 0)
		{
			sustainSprite.x = this.x + this.width/2 - sustainSprite.width/2;
			sustainSprite.y = this.y + this.height/2;
			sustainSprite.alpha = this.alpha;
			sustainSprite.draw();
		}
		super.draw();

		if(_noteTypeText != null && _noteTypeText.exists && _noteTypeText.visible)
		{
			_noteTypeText.x = this.x + this.width/2 - _noteTypeText.width/2;
			_noteTypeText.y = this.y + this.height/2 - _noteTypeText.height/2;
			_noteTypeText.alpha = this.alpha;
			_noteTypeText.draw();
		}
		if(_singerText != null && _singerText.exists)
		{
			_singerText.x = this.x + this.width/2 - _singerText.width/2;
			_singerText.y = this.y + this.height - _singerText.height + 2;
			_singerText.alpha = this.alpha;
			_singerText.draw();
		}
	}

	override function destroy()
	{
		sustainSprite = FlxDestroyUtil.destroy(sustainSprite);
		holdBody = FlxDestroyUtil.destroy(holdBody);
		holdEnd = FlxDestroyUtil.destroy(holdEnd);
		super.destroy();
	}
}

class EventMetaNote extends MetaNote
{
	public var eventText:FlxText;
	public function new(time:Float, eventData:Dynamic)
	{
		super(time, -1, eventData);
		this.isEvent = true;
		events = eventData[1];
		//trace('events: $events');
		
		loadGraphic(Paths.image('editors/eventIcon'));
		setGraphicSize(ChartingState.GRID_SIZE);
		updateHitbox();

		eventText = new FlxText(0, 0, 400, '', 12);
		eventText.setFormat(Paths.font('vcr.ttf'), 12, FlxColor.WHITE, RIGHT);
		eventText.scrollFactor.x = 0;
		updateEventText();
	}
	
	override function draw()
	{
		if(eventText != null && eventText.exists && eventText.visible)
		{
			eventText.y = this.y + this.height/2 - eventText.height/2;
			eventText.alpha = this.alpha;
			eventText.draw();
		}
		super.draw();
	}

	override function setSustainLength(v:Float, stepCrochet:Float, zoom:Float = 1, exact:Bool = false) {}

	public var events:Array<Array<String>>;
	public function updateEventText()
	{
		var myTime:Float = Math.floor(this.strumTime);
		if(events.length == 1)
		{
			var event = events[0];
			eventText.text = 'Event: ${event[0]} ($myTime ms)\nValue 1: ${event[1]}\nValue 2: ${event[2]}';
		}
		else if(events.length > 1)
		{
			var eventNames:Array<String> = [for (event in events) event[0]];
			eventText.text = '${events.length} Events ($myTime ms):\n${eventNames.join(', ')}';
		}
		else eventText.text = 'ERROR FAILSAFE';
	}

	override function destroy()
	{
		eventText = FlxDestroyUtil.destroy(eventText);
		super.destroy();
	}
}