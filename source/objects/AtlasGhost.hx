package objects;

#if flxanimate
import objects.Character.AtlasPose;

/**
 * The afterimage of a texture atlas character (the Ghost Notes option). An atlas has no single image to copy: its character draws
 * the pose it had once more, here, on each frame the ghost is on the screen.
 */
class AtlasGhost extends FlxSprite
{
	var character:Character;
	var pose:AtlasPose;
	var age:Float = 0;

	public function new(character:Character)
	{
		super(character.x, character.y);
		this.character = character;
		pose = character.atlasPose();
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);
		age += elapsed;
	}

	override function draw():Void
	{
		@:privateAccess if(character != null && character.exists) character.drawAtlasPose(pose, x, y, alpha, age, _cameras);
	}

	override function destroy():Void
	{
		character = null;
		pose = null;
		super.destroy();
	}
}
#end
