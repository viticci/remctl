// App-relative deep links into the Reminders workspace. Codex opens them in
// the global workspace and, when it is already open, sends the new path to
// that same tab instead of opening another one. The marketplace name matches
// .agents/plugins/marketplace.json; a plugin published straight to ChatGPT
// would drop the "@remctl-local" part.
export const WORKSPACE_LINK_BASE = "codex://plugins/remctl@remctl-local/app/open_workspace";

// Built-in views a link can open, in sidebar order.
export const LINK_VIEWS = ["today", "scheduled", "flagged", "all", "completed", "assigned", "urgent", "overdue", "deleted"];

export type Route =
  | { view: string; listId?: number; smartId?: number }
  | { reminder: string | number };

// The app-relative path for a workspace query, or null for views without one
// (search results, inline tool results).
export function routePath(query: { view?: string; listId?: number; smartId?: number }): string | null {
  if (query.listId) return `/list/${query.listId}`;
  if (query.smartId) return `/smart/${query.smartId}`;
  return query.view && LINK_VIEWS.includes(query.view) ? `/${query.view}` : null;
}

export function workspaceLink(path: string): string {
  return `${WORKSPACE_LINK_BASE}?path=${encodeURIComponent(path)}`;
}

// Parses an app-relative path such as "/list/12" or "/reminder/UUID". A
// numeric reminder ID stays a number, because the workspace looks up strings
// as UUIDs. Accepts a query string, which Codex keeps on the path, and ignores it.
export function parseRoute(path: string | undefined | null): Route | null {
  if (!path) return null;
  const parts = path.split("?")[0].split("/").filter(Boolean);
  const [kind, value] = parts;
  if (kind === "reminder" && value) return { reminder: /^\d+$/.test(value) ? Number(value) : decodeURIComponent(value) };
  if (kind === "list" && /^\d+$/.test(value || "")) return { view: "list", listId: Number(value) };
  if (kind === "smart" && /^\d+$/.test(value || "")) return { view: "smart", smartId: Number(value) };
  if (kind && LINK_VIEWS.includes(kind)) return { view: kind };
  return null;
}
