import { LaunchProps, showHUD, showToast, Toast } from "@raycast/api";

import { parseQuickAdd, quickAdd } from "./lib/quick";
import { cachedSnapshot } from "./lib/store";

export default async function Command(props: LaunchProps<{ arguments: Arguments.QuickAdd }>) {
  const text = props.fallbackText ?? props.arguments.title;
  const fields = parseQuickAdd(text);
  if (!fields.title) {
    await showToast({ style: Toast.Style.Failure, title: "Type a title first" });
    return;
  }
  try {
    const result = await quickAdd({ ...fields, due: props.arguments.due?.trim() || undefined });
    const list =
      result.resolvedList?.title ??
      cachedSnapshot()?.lists.find((item) => item.id === fields.listId)?.title ??
      fields.list;
    const due = props.arguments.due ? ` · ${props.arguments.due}` : "";
    await showHUD(`✓ Added “${fields.title}”${list ? ` to ${list}` : ""}${due}`);
  } catch (error) {
    await showToast({
      style: Toast.Style.Failure,
      title: "Couldn't add the reminder",
      message: error instanceof Error ? error.message : String(error),
    });
  }
}
