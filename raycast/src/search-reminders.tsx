import { RemindersView } from "./components/RemindersView";

export default function Command() {
  return (
    <RemindersView initialView="all" searchBarPlaceholder="Search titles, notes, lists, sections, tags, and links" />
  );
}
