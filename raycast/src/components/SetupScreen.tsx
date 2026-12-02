import {
  Action,
  ActionPanel,
  Detail,
  Icon,
  Keyboard,
  launchCommand,
  LaunchType,
  openExtensionPreferences,
} from "@raycast/api";
import { ComponentType, useState } from "react";
import { DOWNLOAD_URL, INSTALL_URL, installProblem, SETUP_COMMAND, type SetupProblem } from "../lib/setup";

const INSTALL_MARKDOWN = `
![RemCTL](icon.png?raycast-width=80&raycast-height=80)

# Install RemCTL

This extension works through **RemCTL**, a free and open-source app for Apple Reminders. It needs RemCTL 2.8 or later and macOS 14 or later.

1. Download **RemCTL-arm64.dmg** from RemCTL's latest release.
2. Open it and double-click **Install RemCTL**. The installer asks for your Mac password once, then walks you through Reminders access.
3. Come back here and press **⌘R** to check again.

On an Intel Mac, build RemCTL from source with the install guide.
`;

function setupMarkdown(message: string) {
  return `
![RemCTL](icon.png?raycast-width=80&raycast-height=80)

# Finish Setting Up RemCTL

RemCTL is installed, but it can't reach Reminders yet.

> ${message.replace(/\n+/g, " ")}

Open Terminal and run \`${SETUP_COMMAND}\`. It picks up setup where it stopped and walks you through each permission RemCTL needs. Then come back here and press **⌘R**.

**RemCTL Status** shows the full health report.
`;
}

/** The first screen when RemCTL is missing or not ready: what to do, and a link, instead of an error. */
export function SetupScreen({ problem, onRetry }: { problem: SetupProblem; onRetry: () => void }) {
  const install = problem.kind === "install";
  return (
    <Detail
      navigationTitle={install ? "Install RemCTL" : "Finish Setting Up RemCTL"}
      markdown={install ? INSTALL_MARKDOWN : setupMarkdown(problem.message)}
      actions={
        <ActionPanel>
          {install ? (
            <>
              <Action.OpenInBrowser title="Download RemCTL" icon={Icon.Download} url={DOWNLOAD_URL} />
              <Action.OpenInBrowser title="Open Install Guide" icon={Icon.Book} url={INSTALL_URL} />
            </>
          ) : (
            <>
              <Action.CopyToClipboard title={`Copy "${SETUP_COMMAND}"`} content={SETUP_COMMAND} />
              <Action
                title="Open RemCTL Status"
                icon={Icon.Heartbeat}
                onAction={() => launchCommand({ name: "remctl-status", type: LaunchType.UserInitiated })}
              />
              <Action.OpenInBrowser title="Open Install Guide" icon={Icon.Book} url={INSTALL_URL} />
            </>
          )}
          <Action
            title="Check Again"
            icon={Icon.ArrowClockwise}
            shortcut={Keyboard.Shortcut.Common.Refresh}
            onAction={onRetry}
          />
          <Action title="Set RemCTL Path…" icon={Icon.Gear} onAction={openExtensionPreferences} />
        </ActionPanel>
      }
    />
  );
}

/** Wrap a view command so it shows the install screen, not an error, when RemCTL is missing. */
export function withRemctl<P extends object>(Command: ComponentType<P>) {
  return function RemctlGate(props: P) {
    const [problem, setProblem] = useState(installProblem);
    if (problem) return <SetupScreen problem={problem} onRetry={() => setProblem(installProblem())} />;
    return <Command {...props} />;
  };
}
