import { createHash } from "node:crypto";

export function postingRevision(job: { title: string; description: string }) {
  return createHash("sha256").update(JSON.stringify([job.title, job.description])).digest("hex");
}

export const levels = ["Junior", "Mid", "Senior", "Lead"];
export const modes = ["Remote", "Hybrid", "On-site"];

export function experience(title: string) {
  if (/\b(lead|principal|staff|head of)\b/i.test(title)) return "Lead";
  if (/\b(senior|sr|iii)\b/i.test(title)) return "Senior";
  if (/\b(junior|jr|entry[- ]level|graduate|intern)\b/i.test(title)) return "Junior";
  if (/\b(mid|intermediate|ii)\b/i.test(title)) return "Mid";
  return null;
}

export function workMode(text: string) {
  if (/\bhybrid\b/i.test(text)) return "Hybrid";
  if (/\b(on[- ]?site|in[- ]office|non[- ]remote)\b/i.test(text)) return "On-site";
  if (/\b(remote|work from home)\b/i.test(text)) return "Remote";
  return null;
}
