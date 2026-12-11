package backend.macro;

/**
 * Whether this copy of the game is an official build of the Vortex Engine: one built on its author's PC, or by the GitHub Actions of
 * its own repository. They have the file `OFFICIAL` beside this one, which isn't in the repository (see .gitignore): a fork, or a
 * copy built from the source by someone else, doesn't. Online uses it to tell the other player (see backend.NetworkManager).
 *
 * It isn't a lock: anyone can change it in their own copy. It only tells honest forks apart, so players know who they're playing with.
 */
class OfficialBuild
{
	public static macro function check():haxe.macro.Expr
	{
		var found:Bool = try {
			haxe.macro.Context.resolvePath('backend/macro/OFFICIAL') != null;
		} catch (e:Dynamic) false;
		return macro $v{found};
	}
}
