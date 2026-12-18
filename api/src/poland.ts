import { convert } from "html-to-text";
import { experience, workMode } from "./jobDetails.ts";
import type { JobPosting } from "./jobs.ts";

const boards = ["CDPROJEKTRED", "BoschGroup", "METROMAKRO", "JYSK", "AccorHotel"];
const endpoint = "https://api.smartrecruiters.com/v1/companies/";

type Listing = {
  id: string; name: string; company: { name: string }; releasedDate: string; visibility: string;
  location: { fullLocation: string; country: string; hybrid?: boolean; remote?: boolean };
};

async function load(board: string) {
  const jobs: JobPosting[] = [];
  let offset = 0;
  const signal = AbortSignal.timeout(20000);
  do {
    const response = await fetch(endpoint + board + "/postings?country=pl&limit=100&offset=" + offset, { signal });
    if (!response.ok) throw new Error("Board unavailable");
    const page = await response.json() as { content: Listing[]; totalFound: number };
    if (!Array.isArray(page.content) || !Number.isSafeInteger(page.totalFound) || page.totalFound < 0)
      throw new Error("Invalid board");
    for (const row of page.content) {
      if (row.visibility !== "PUBLIC" || row.location.country !== "pl") continue;
      const postedAt = Date.parse(row.releasedDate);
      if (!/^\d+$/.test(row.id) || !Number.isFinite(postedAt) || !row.name.trim() || !row.company.name)
        throw new Error("Invalid listing");
      const title = row.name.trim();
      jobs.push({
        id: "smart:" + board.toLowerCase() + ":" + row.id, title, company: row.company.name,
        originalURL: "https://jobs.smartrecruiters.com/" + board + "/" + row.id,
        location: row.location.fullLocation || "Poland", inPoland: true, description: "",
        updatedAt: postedAt, postedAt, revision: null, level: experience(title),
        mode: row.location.hybrid ? "Hybrid" : row.location.remote ? "Remote" : workMode(title),
      });
    }
    offset += page.content.length;
    if (offset >= page.totalFound) return { jobs, complete: true };
    if (!page.content.length || offset > 5000) throw new Error("Incomplete board");
  } while (true);
}

export const polishBoards = boards.map(board => ({
  key: "smart:" + board.toLowerCase(), load: () => load(board),
}));

// Descriptions are only available individually. Fetch on demand instead of polling every ad.
export async function smartDescription(id: string) {
  const [, token, number] = id.split(":");
  const board = boards.find(name => name.toLowerCase() === token);
  if (!board || !/^\d+$/.test(number)) throw new Error("Unknown posting");
  const response = await fetch(endpoint + board + "/postings/" + number, { signal: AbortSignal.timeout(9000) });
  if (response.status === 404) return { description: "", isActive: false };
  if (!response.ok) throw new Error("Posting unavailable");
  const data = await response.json() as { jobAd: { sections: Record<string, { text: string }> } };
  const sections = data.jobAd.sections;
  const description = ["jobDescription", "qualifications", "additionalInformation", "companyDescription"]
    .map(key => sections[key]?.text).filter(Boolean).map(html => convert(html, { wordwrap: false })).join("\n\n");
  return { description, isActive: true };
}
