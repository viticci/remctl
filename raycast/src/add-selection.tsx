import { getSelectedText, showHUD, showToast, Toast } from "@raycast/api";
import { parseQuickAdd, quickAdd } from "./lib/quick";

/** One reminder from the selection; several lines become one reminder with notes. */
export default async function Command() {
  let text: string;
  try {
    text = (await getSelectedText()).trim();
  } catch {
    await showToast({ style: Toast.Style.Failure, title: "Select some text first" });
    return;
  }
  const [first, ...rest] = text.split("\n");
  const fields = parseQuickAdd(first.slice(0, 250));
  try {
    await quickAdd({ ...fields, notes: rest.join("\n").trim() || undefined });
    await showHUD(`✓ Added “${fields.title}”`);
  } catch (error) {
    await showToast({
      style: Toast.Style.Failure,
      title: "Couldn't add the reminder",
      message: error instanceof Error ? error.message : String(error),
    });
  }
}
