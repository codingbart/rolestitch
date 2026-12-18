import { levels, modes } from "./jobDetails.ts";
import type { JobPosting } from "./jobs.ts";

export function normalized(text: string) {
  return text.toLowerCase().normalize("NFD").replace(/\p{M}/gu, "").replaceAll("ł", "l");
}

// Mirror the offline filters in JobSpecialty.swift for saved jobs.
const specialties = new Map<string, (has: (...terms: string[]) => boolean) => boolean>([
  ["IT & Technology", has => has("software", "it", "technology", "developer", "programmer", "systems engineer", "solutions engineer", "technical support", "technical architect", "engineering manager", "informatyk", "programista")],
  ["Marketing & Sales", has => has("marketing", "sales", "account executive", "account manager", "business development", "growth manager", "copywriter", "commercial manager", "social media", "sprzedaż", "sprzedawca", "handlowiec", "handlowy", "handlowa")],
  ["Finance & Accounting", has => has("finance", "financial", "accounting", "accountant", "audit", "auditor", "tax", "payroll", "treasury", "controller", "accounts payable", "accounts receivable", "banking", "credit", "księgowy", "księgowa", "finanse")],
  ["Healthcare", has => has("healthcare", "medical", "nurse", "doctor", "physician", "clinical", "therapist", "physiotherapist", "psychologist", "pharmacist", "médecin", "infirmier", "lekarz", "pielęgniarka")],
  ["Logistics", has => has("logistics", "supply chain", "warehouse", "fulfillment", "freight", "customs", "delivery driver", "courier", "fleet", "transportation", "procurement", "shipping", "magazynier", "logistyka", "kurier", "kierowca")],
  ["Construction", has => has("construction", "civil engineer", "site manager", "site engineer", "building engineer", "electrician", "carpenter", "plumber", "surveyor", "estimator", "budowa", "budowy", "elektryk")],
  ["Hospitality", has => has("hospitality", "hotel", "restaurant", "chef", "cook", "barista", "bartender", "front desk", "waiter", "waitress", "housekeeping", "kitchen", "concierge", "food and beverage", "sous chef", "kelner", "kucharz", "recepcjonista", "recepcjonistka")],
  ["Retail", has => has("retail", "store manager", "store associate", "sales associate", "keyholder", "key holder", "cashier", "merchandiser", "sklep", "kasjer", "kasjerka", "sprzedawca", "sprzedawczyni", "hali")],
  ["Education", has => has("education", "teacher", "teaching", "educator", "tutor", "instructor", "pedagogy", "curriculum", "instructional designer", "nauczyciel", "lektor")],
  ["Administration", has => has("administration", "administrative", "executive assistant", "office manager", "office coordinator", "personal assistant", "receptionist", "office assistant", "administracja", "asystent", "asystentka")],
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

const technology = "IT & Technology";
const techSpecialties = [...specialties.keys()].slice([...specialties.keys()].indexOf("Frontend"));

export function parsePage(params: URLSearchParams) {
  const size = params.get("limit") ?? "30";
  const region = params.get("region") ?? "all";
  const filters = [...new Set(params.getAll("specialty"))];
  const query = normalized(params.get("q")?.trim() ?? "");
  const level = params.get("level");
  const mode = params.get("mode");
  const companies = [...new Set(params.getAll("company"))];
  const days = params.get("days");
  if ((level !== null && !levels.includes(level)) || (mode !== null && !modes.includes(mode)) ||
      (days !== null && !["1", "7", "30"].includes(days)) ||
      companies.some(company => !company.trim() || company.length > 120)) return;
  const since = days ? Date.now() - Number(days) * 86400000 : null;
  const after = params.get("after");
  if (after !== null && !/^\d{1,13}$/.test(after)) return;
  const cursor = params.get("cursor");
  const key = cursor?.match(/^(\d{1,16}):([a-z0-9:-]{1,120})$/);
  if (!/^[1-9]\d?$|^100$/.test(size) || !["all", "poland", "international"].includes(region)
      || (cursor !== null && !key) || filters.some(filter => !specialties.has(filter))) return;

  return { size: Number(size), region, filters, query, key, level, mode, companies, since, after: Number(after) };
}

export function classify(title: string) {
  const words = " " + title.toLowerCase().split(/[^\p{L}\p{N}]+/u).join(" ") + " ";
  const has = (...terms: string[]) => terms.some(term => words.includes(" " + term + " "));
  const labels = [...specialties].filter(([, matches]) => matches(has)).map(([label]) => label);
  if (!labels.includes(technology) && labels.some(label => techSpecialties.includes(label))) labels.push(technology);
  return labels;
}

export function jobPage(all: JobPosting[], params: URLSearchParams) {
  const parsed = parsePage(params);
  if (!parsed) return;
  const { size, region, filters, query, key } = parsed;
  const matches = all.filter(job => {
    if (parsed.after && (job.firstSeen ?? 0) <= parsed.after) return false;
    if (parsed.level && job.level !== parsed.level) return false;
    if (parsed.mode && job.mode !== parsed.mode) return false;
    if (parsed.companies.length && !parsed.companies.includes(job.company)) return false;
    if (parsed.since && (!job.postedAt || job.postedAt < parsed.since)) return false;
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
    companies: [...new Set(all.map(job => job.company))].sort(),
    jobs: page.map(({ description, updatedAt, ...job }) => job),
    total: matches.length,
    nextCursor: last && remaining.length > page.length ? `${last.updatedAt}:${last.id}` : null,
  };
}
