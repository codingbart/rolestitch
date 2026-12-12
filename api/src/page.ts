import type { JobPosting } from "./jobs.ts";

export function normalized(text: string) {
  return text.toLowerCase().normalize("NFD").replace(/\p{M}/gu, "").replaceAll("ł", "l");
}

// Mirror the offline filters in JobSpecialty.swift for saved and sample jobs.
const specialties = new Map<string, (has: (...terms: string[]) => boolean) => boolean>([
  ["Frontend", has => has("frontend", "front end", "ui developer", "ui engineer")
    || (!has("fullstack", "full stack", "react native", "backend", "back end")
      && has("react", "angular", "vue", "next js", "nextjs"))],
  ["Backend", has => has("backend", "back end", "server side", "api developer")
    || (!has("fullstack", "full stack", "frontend", "front end", "android")
      && has("java developer", "java engineer", "spring boot", "node js", "nodejs", "php developer"))],
  ["Full Stack", has => has("fullstack", "full stack")],
  ["Mobile", has => has("ios", "android", "mobile", "flutter", "react native", "swiftui")],
  ["QA", has => has("qa", "sdet", "quality assurance", "test engineer", "test automation", "tester")],
  ["DevOps", has => has("devops", "dev ops", "sre", "site reliability", "cloud engineer", "platform engineer", "infrastructure engineer")],
  ["Data", has => has("data", "analytics", "business intelligence", "bi developer", "database")],
  ["AI / ML", has => has("ai", "ml", "machine learning", "artificial intelligence", "genai", "llm", "mlops")],
  ["Security", has => has("security", "cybersecurity", "infosec", "devsecops")],
  ["UX / UI", has => has("ux", "ui designer", "user experience", "product designer", "interaction designer")],
  ["Product", has => has("product manager", "product owner", "product management", "product analyst", "head of product")],
]);

export function parsePage(params: URLSearchParams) {
  const size = params.get("limit") ?? "30";
  const region = params.get("region") ?? "all";
  const filters = [...new Set(params.getAll("specialty"))];
  const query = normalized(params.get("q")?.trim() ?? "");
  const cursor = params.get("cursor");
  const key = cursor?.match(/^(\d{1,16}):([a-z0-9:-]{1,120})$/);
  if (!/^[1-9]\d?$|^100$/.test(size) || !["all", "poland", "international"].includes(region)
      || (cursor !== null && !key) || filters.some(filter => !specialties.has(filter))) return;

  return { size: Number(size), region, filters, query, key };
}

export function classify(title: string) {
  const words = " " + title.toLowerCase().split(/[^\p{L}\p{N}]+/u).join(" ") + " ";
  const has = (...terms: string[]) => terms.some(term => words.includes(" " + term + " "));
  return [...specialties].filter(([, matches]) => matches(has)).map(([label]) => label);
}

export function jobPage(all: JobPosting[], params: URLSearchParams) {
  const parsed = parsePage(params);
  if (!parsed) return;
  const { size, region, filters, query, key } = parsed;
  const matches = all.filter(job => {
    if (region !== "all" && job.inPoland !== (region === "poland")) return false;
    if (query && ![job.title, job.company, job.location].some(text => normalized(text).includes(query))) return false;
    if (!filters.length) return true;
    return classify(job.title).some(label => filters.includes(label));
  });

  // Newest first, breaking ties by ID so equal timestamps can cross page boundaries.
  const remaining = key ? matches.filter(job => job.updatedAt < Number(key[1])
    || (job.updatedAt === Number(key[1]) && job.id > key[2])) : matches;
  const page = remaining.slice(0, Number(size));
  const last = page.at(-1);
  return {
    jobs: page.map(({ id, title, company, location, inPoland, originalURL }) => ({
      id, title, company, location, inPoland, originalURL,
    })),
    total: matches.length,
    nextCursor: last && remaining.length > page.length ? `${last.updatedAt}:${last.id}` : null,
  };
}
