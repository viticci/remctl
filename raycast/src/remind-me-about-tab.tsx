import { BrowserExtension, environment, LaunchProps, showHUD, showToast, Toast } from "@raycast/api";
import { quickAdd } from "./lib/quick";

/** Save the browser's active tab as a reminder; with private features on, the URL is a rich link. */
export default async function Command(props: LaunchProps<{ arguments: Arguments.RemindMeAboutTab }>) {
  if (!environment.canAccess(BrowserExtension)) {
    await showToast({ style: Toast.Style.Failure, title: "Install the Raycast browser extension first" });
    return;
  }
  try {
    const tab = (await BrowserExtension.getTabs()).find((item) => item.active);
    if (!tab?.url) throw new Error("No active browser tab");
    const title = tab.title?.trim() || new URL(tab.url).host;
    await quickAdd({ title, url: tab.url, due: props.arguments.due?.trim() || undefined });
    await showHUD(`✓ Remind me about “${title}”`);
  } catch (error) {
    await showToast({
      style: Toast.Style.Failure,
      title: "Couldn't save the tab",
      message: error instanceof Error ? error.message : String(error),
    });
  }
}
