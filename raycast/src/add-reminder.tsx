import { LaunchProps } from "@raycast/api";
import { ReminderForm } from "./components/ReminderForm";

export default function Command(props: LaunchProps) {
  return <ReminderForm isRoot draftValues={props.draftValues} defaults={{ title: props.fallbackText }} />;
}
