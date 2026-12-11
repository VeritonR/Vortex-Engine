package funkin.play.cutscene.type;

/**
 * V-Slice 0.9's kinds of cutscene, for `CutsceneQueue.queueCutscene(id, type)`: one made by a script (`class X extends Cutscene`),
 * a video, or a dialogue. (0.8's `funkin.play.cutscene.CutsceneType`, STARTING/MIDSONG/ENDING, is another thing: when a video plays.)
 */
enum CutsceneType
{
	CUSTOM;
	VIDEO;
	CONVERSATION;
}
