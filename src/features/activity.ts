import type { Job } from "../types";
export interface Activity {
  when: number;
  action: string;
  target: string;
  success: boolean;
}
const key = "archdeck-activity";
export function readActivity(): Activity[] {
  try {
    const rows = JSON.parse(localStorage.getItem(key) || "[]");
    if (!Array.isArray(rows)) return [];
    return rows.filter(
      (r) =>
        r &&
        typeof r.when === "number" &&
        typeof r.action === "string" &&
        typeof r.target === "string" &&
        typeof r.success === "boolean",
    );
  } catch {
    return [];
  }
}
export function recordActivity(job: Job, success: boolean) {
  // Keep prompts, terminal content, file paths and passwords out of the history.
  const target = ["install", "remove", "restart", "firmware"].includes(
    job.action,
  )
    ? job.package?.id
    : job.package?.source;
  const row: Activity = {
    when: Date.now(),
    action: job.action,
    target: target || "",
    success,
  };
  localStorage.setItem(
    key,
    JSON.stringify([row, ...readActivity()].slice(0, 200)),
  );
}
export function clearActivity() {
  localStorage.removeItem(key);
}
