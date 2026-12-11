package funkin.util.tasks;

// (V-Slice's own imports, from its funkin/import.hx: this file is V-Slice's)
#if !macro
import funkin.util.Constants;
import funkin.Assets;
import funkin.Paths;
import funkin.Preferences;
import flixel.FlxG;
import haxe.ds.Option;

using Lambda;
using StringTools;
using thx.Arrays;
using funkin.util.tools.ArraySortTools;
using funkin.util.tools.ArrayTools;
using funkin.util.tools.FloatTools;
using funkin.util.tools.Int64Tools;
using funkin.util.tools.IntTools;
using funkin.util.tools.IteratorTools;
using funkin.util.tools.MapTools;
using funkin.util.tools.SongEventDataArrayTools;
using funkin.util.tools.SongNoteDataArrayTools;
using funkin.util.tools.StringTools;
using funkin.util.AnsiUtil;
#end

import lime.system.ThreadPool;
import lime.app.Promise;
import lime.app.Future;
import lime.app.Future.FutureWork;
import lime.system.WorkOutput.ThreadMode;
import haxe.Constraints.NotVoid;

/**
 * A utility class which provides functions for performing parallel tasks in a thread-safe, cross-platform manner.
 * NOTE: You can safely issue tasks to this even when FEATURE_MULTITHREADING is disabled.
 * Tasks will simply be run asynchronously, but still on the main thread.
 *
 * @see https://player03.com/openfl/threads-guide/
 */
@:access(lime.app.Future.FutureWork)
#if cpp
@:cppInclude('thread')
#end
class TaskHandler
{
  /**
   * TaskHandler has been refactored to share the same ThreadPool used by Lime to handle Futures.
   * We determine the thread limit proportional to the current hardware.
   */
  public static function initialize():Void
  {
    trace('[TASK] Starting async task thread pool...');

    #if (cpp || js)
    #if cpp
    final concurrentThreads:Int = untyped __cpp__('std::thread::hardware_concurrency()');
    #elseif js
    final concurrentThreads:Int = js.Browser.navigator.hardwareConcurrency;
    #end

    // Don't use ALL the threads, this prevents issues with audio playback.
    #if mobile
    final maxThreads:Int = Std.int(Math.max(1, Math.ceil(concurrentThreads / 4)));
    #else
    final maxThreads:Int = Std.int(Math.max(1, concurrentThreads / 2));
    #end

    // Don't permanently maintain an active thread.
    FutureWork.minThreads = 0;
    // Limit the number of active threads based on hardware.
    FutureWork.maxThreads = maxThreads;

    trace('[TASK] Maximum threads set to: $maxThreads');
    trace('[TASK] Thread pool configured...');
    #end
  }

  /**
   * Queue a task to be performed asynchronously.
   * More complicated than `getSimpleTask()`, but can perform tasks over multiple iterations,
   * and can report progress back to the main thread.
   *
   * @param params The parameters for the task:
   * @param task A function of the form `(currentState:State, workOutput:WorkOutput)->Void`
   *   `currentState` is a dynamic object which persists between calls of the task.
   *   `workOutput` has functions `sendComplete`, `sendProgress`, `sendError` to report back to the main thread.
   * @param initialState The `State` object to pass to the task the first time it runs.
   * @param promise A Promise which should be resolved when the task is done.
   *   Use `new Promise<T>()` to create one with the correct return type.
   * @return A Future which provides completion status for the task.
   *   You can use `onComplete()` to perform actions when the task is done,
   *   or `onProgress()` to perform actions when the task reports partial progress.
   */
  public static function performTask<T:NotVoid>(params:PerformTaskParams, promise:Promise<T>):Future<T>
  {
    // Defaults to `SINGLE_THREADED` on web, `MULTI_THREADED` on platforms that support multithreading.
    var useMultithreading = params.useMultithreading ?? (#if FEATURE_MULTITHREADING true #else false #end);
    var threadMode:ThreadMode = useMultithreading ? ThreadMode.MULTI_THREADED : ThreadMode.SINGLE_THREADED;

    params.initialState ??= {};

    // (the official Lime's FutureWork only runs a function that returns its result: a pool of one thread runs the task the way
    // V-Slice's Lime does, with its progress, result and error going to the promise)
    var pool:ThreadPool = new ThreadPool(0, 1, threadMode);
    pool.onComplete.add(function(result:Dynamic) promise.complete(result));
    pool.onError.add(function(error:Dynamic) promise.error(error));
    pool.onProgress.add(function(progress:Dynamic) {
      var done:Int = Std.int(Reflect.field(progress, 'progress') ?? 0);
      var total:Int = Std.int(Reflect.field(progress, 'total') ?? 0);
      promise.progress(done, total);
    });
    pool.run(params.task, params.initialState);

    return promise.future;
  }

  /**
   * Queue a simple task to be performed asynchronously.
   *
   * @param task A function, with a return value, to be executed in parallel with the main thread.
   *   Note this HAS to return something, otherwise callbacks would try (and fail) to use `Void` as an argument,
   *   and it'll fail to build with `'void' cannot be used as a function parameter`.
   *   Just `return true` if you don't need a return value.
   * @return A Future, which provides completion status for the task.
   *   You can use `onComplete((result) -> {})` to perform actions in the main thread when the task is done,
   *   or `then((result) -> {})` to chain tasks together.
   */
  public static function performSimpleTask<T:NotVoid>(task:Void->T, ?useMultithreading:Bool):Future<T>
  {
    final USE_MULTITHREADING:Bool = useMultithreading ?? (#if FEATURE_MULTITHREADING true #else false #end);
    var future = new Future<T>(task, USE_MULTITHREADING);
    return future;
  }

  /**
   * @return The number of asynchronous tasks the thread pool is working on.
   */
  public static function countJobsInProgress():Int
  {
    return FutureWork.activeJobs;
  }

  /**
   * @return `false` if we are currently not in the main thread (i.e. we are in a worker thread).
   */
  public static function isMainThread():Bool
  {
    // NOTE: This function works even if FEATURE_MULTITHREADING is disabled (it just always returns true).
    return ThreadPool.isMainThread();
  }
}

/**
 * Parameters to be passed to `TaskHandler.performTask()`
 */
typedef PerformTaskParams =
{
  /**
   * The task to perform.
   * Must be a function which takes a `State` and a `WorkOutput` as arguments and returns nothing.
   */
  var task:Task;

  /**
   * The initial state to pass to the task.
   * Tasks that perform a small amount of work at a time before completing can modify this state
   * to pass information to the next iteration of the task.
   */
  var ?initialState:State;

  /**
   * Whether the task should be performed using a separate thread.
   * On platforms supporting multiple threads, this effectively allows queuing parallel work.
   *
   * Defaults to `true` if `FEATURE_MULTITHREADING` is enabled, you can pass `false` to force the work onto the main thread.
   */
  var ?useMultithreading:Bool;
}

/**
 * An object which handles the status of tasks.
 * Call `sendProgress()` or `sendComplete()` or `sendError()` to send status to the main thread.
 */
typedef WorkOutput = lime.system.WorkOutput;

/**
 * An object which handles the state for tasks.
 * Add any parameters you want here to pass into the running task.
 */
typedef State = lime.system.WorkOutput.State;

/**
 * A task to be performed.
 * Must be a function of the form `(State, WorkOutput) -> Void`
 */
typedef Task = lime.system.WorkOutput.WorkFunction<State->WorkOutput->Void>;
