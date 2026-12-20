/** 瀑布流会话任务标记；与 Android 侧保持一致。 */
export const WATERFALL_TASK_PREFIX: string = 'waterfall::';

export function waterfallPathOf(workflowPath: string, batchId: string = ''): string {
  return batchId.length > 0
    ? `${WATERFALL_TASK_PREFIX}${batchId}::${workflowPath}`
    : WATERFALL_TASK_PREFIX + workflowPath;
}

export function waterfallSourcePath(workflowPath: string | null): string | null {
  if (workflowPath === null || !workflowPath.startsWith(WATERFALL_TASK_PREFIX)) {
    return null;
  }
  const body: string = workflowPath.substring(WATERFALL_TASK_PREFIX.length);
  const separator: number = body.indexOf('::');
  return separator >= 0 ? body.substring(separator + 2) : body;
}

export function waterfallMatches(workflowPath: string | null, sourcePath: string): boolean {
  return waterfallSourcePath(workflowPath) === sourcePath;
}

export function isWaterfallPath(workflowPath: string | null): boolean {
  return workflowPath !== null && workflowPath.startsWith(WATERFALL_TASK_PREFIX);
}
