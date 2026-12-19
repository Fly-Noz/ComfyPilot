/** 瀑布流会话任务标记；与 Android 侧保持一致。 */
export const WATERFALL_TASK_PREFIX: string = 'waterfall::';

export function waterfallPathOf(workflowPath: string): string {
  return WATERFALL_TASK_PREFIX + workflowPath;
}

export function isWaterfallPath(workflowPath: string | null): boolean {
  return workflowPath !== null && workflowPath.startsWith(WATERFALL_TASK_PREFIX);
}
