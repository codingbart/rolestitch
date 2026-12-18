import { polishBoards } from "./poland.ts";
import { experience, workMode, postingRevision } from "./jobDetails.ts";
import { decodeHTML } from "entities";
import { convert } from "html-to-text";

export type Job = {
  id: string;
  title: string;
  company: string;
  location: string;
  inPoland: boolean;
  originalURL: string;
  level: string | null;
  mode: string | null;
  postedAt: number | null;
  revision: string | null;
  firstSeen?: number;
};

export type JobPosting = Job & { description: string; updatedAt: number };

const ashbyBoards = [
  { token: "zowie", company: "Zowie" },
  { token: "n8n", company: "n8n" },
  { token: "clickup", company: "ClickUp" },
  { token: "elevenlabs", company: "ElevenLabs" },
  { token: "alan", company: "Alan" },
  { token: "preply", company: "Preply" },
  { token: "nory", company: "Nory" },
];

const leverBoards = [
  { token: "palantir", company: "Palantir" },
  { token: "airalo", company: "Airalo" },
];

const boards = [
  { token: "transfergo", company: "TransferGo" },
  { token: "wolt", company: "Wolt" },
  { token: "hellofresh", company: "HelloFresh" },
  { token: "flexport", company: "Flexport" },
  { token: "edmentum", company: "Edmentum" },
  { token: "sohohouseco", company: "Soho House & Co" },
  { token: "reformation", company: "Reformation" },
  { token: "fieldwire", company: "Fieldwire" },
  { token: "affirm", company: "Affirm" },
  { token: "discord", company: "Discord" },
  { token: "pinterest", company: "Pinterest" },
  { token: "boxinc", company: "Box" },
  { token: "rtbhouse", company: "RTB House" },
  { token: "capco", company: "Capco" },
  { token: "addepar1", company: "Addepar" },
];

const polandLocation = /(?<![\p{L}\p{N}])(?:poland|polska|warsaw|warszawa|krak[oó]w|cracow|wroc[łl]aw|gda[ńn]sk|pozna[ńn]|katowice|[łl][oó]d[źz])(?![\p{L}\p{N}])/iu;

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null;
}

function readHttpsUrl(value: unknown): string | undefined {
  if (typeof value !== "string") return;
  const url = URL.parse(value);
  return url?.protocol === "https:" ? url.href : undefined;
}

function readPosting(raw: unknown, board: (typeof boards)[number]): JobPosting | undefined {
  if (!isRecord(raw) || !Number.isSafeInteger(raw.id) || typeof raw.title !== "string") return;
  const originalURL = readHttpsUrl(raw.absolute_url);
  if (!originalURL) return;
  const location = isRecord(raw.location) && typeof raw.location.name === "string"
    ? raw.location.name
    : "";
  const content = typeof raw.content === "string" ? raw.content : "";
  const html = /^\s*&lt;/.test(content) ? decodeHTML(content) : content;
  const description = convert(html, {
    wordwrap: false,
    selectors: [
      { selector: "a", options: { ignoreHref: true } },
      { selector: "img", format: "skip" },
    ],
  }).replace(/\n{3,}/g, "\n\n").trim();
  const published = typeof raw.first_published === "string" ? Date.parse(raw.first_published) : NaN;
  const updatedAt = typeof raw.updated_at === "string" ? Date.parse(raw.updated_at) : NaN;

  return {
    id: `greenhouse:${board.token}:${raw.id}`,
    title: raw.title,
    level: experience(raw.title),
    mode: workMode(raw.title + " " + location),
    postedAt: Number.isFinite(published) ? published : null,
    revision: postingRevision({ title: raw.title, description }),
    company: board.company,
    location,
    inPoland: polandLocation.test(location),
    originalURL,
    description,
    updatedAt: Number.isFinite(updatedAt) ? updatedAt : 0,
  };
}

async function fetchBoard(board: (typeof boards)[number]) {
  const url = `https://boards-api.greenhouse.io/v1/boards/${board.token}/jobs?content=true`;
  const response = await fetch(url, { signal: AbortSignal.timeout(10_000) });
  if (!response.ok) throw new Error(`Greenhouse board ${board.token}: HTTP ${response.status}`);

  const payload: unknown = await response.json();
  if (!isRecord(payload) || !Array.isArray(payload.jobs)) {
    throw new Error(`Greenhouse board ${board.token}: invalid response`);
  }

  const jobs = payload.jobs.flatMap((raw: unknown) => {
    const job = readPosting(raw, board);
    return job ? [job] : [];
  });
  return { jobs, complete: jobs.length === payload.jobs.length };
}

async function fetchLever(board: (typeof leverBoards)[number]) {
  const response = await fetch(`https://api.lever.co/v0/postings/${board.token}?mode=json`, {
    signal: AbortSignal.timeout(10_000),
  });
  if (!response.ok) throw new Error(`Lever board ${board.token}: HTTP ${response.status}`);
  const data: unknown = await response.json();
  if (!Array.isArray(data)) throw new Error("Invalid Lever response");

  const jobs = data.flatMap((raw: unknown) => {
    if (!isRecord(raw) || typeof raw.id !== "string" || !/^[a-f0-9-]{36}$/.test(raw.id)
        || typeof raw.text !== "string") return [];
    const originalURL = readHttpsUrl(raw.hostedUrl);
    if (!originalURL) return [];
    const categories = isRecord(raw.categories) ? raw.categories : {};
    const locations = Array.isArray(categories.allLocations)
      ? categories.allLocations.filter((value): value is string => typeof value === "string")
      : [];
    const location = locations.join(", ") || (typeof categories.location === "string" ? categories.location : "");
    const lists = Array.isArray(raw.lists) ? raw.lists.flatMap((list: unknown) => {
      if (!isRecord(list) || typeof list.content !== "string") return [];
      return [list.text, convert(list.content, { wordwrap: false })];
    }) : [];
    const description = [raw.descriptionPlain, ...lists, raw.additionalPlain]
      .filter((value): value is string => typeof value === "string" && !!value.trim())
      .join("\n\n");
    return [{
      id: `lever:${board.token}:${raw.id}`,
      level: experience(raw.text),
      mode: workMode(String(raw.workplaceType)) ?? workMode(raw.text + " " + location),
      postedAt: typeof raw.createdAt === "number" && raw.createdAt > 0 ? raw.createdAt : null,
      revision: postingRevision({ title: raw.text, description }),
      title: raw.text, company: board.company, location, originalURL, description,
      inPoland: raw.country === "PL" || polandLocation.test(location),
      updatedAt: typeof raw.createdAt === "number" ? raw.createdAt : 0,
    }];
  });
  return { jobs, complete: jobs.length === data.length };
}

function inPoland(location: Record<string, unknown>) {
  const address = location.address;
  const postal = isRecord(address) ? address.postalAddress : null;
  return (isRecord(postal) && ["PL", "Poland"].includes(String(postal.addressCountry))) ||
    (typeof location.location === "string" && polandLocation.test(location.location));
}

async function fetchAshby(board: (typeof ashbyBoards)[number]) {
  const response = await fetch(`https://api.ashbyhq.com/posting-api/job-board/${board.token}`, {
    signal: AbortSignal.timeout(10_000),
  });
  if (!response.ok) throw new Error("Ashby board unavailable");
  const payload: unknown = await response.json();
  if (!isRecord(payload) || !Array.isArray(payload.jobs)) throw new Error("Invalid Ashby response");

  const jobs: JobPosting[] = [];
  let complete = true;
  for (const raw of payload.jobs) {
    if (isRecord(raw) && raw.isListed === false) continue;
    if (!isRecord(raw) || raw.isListed !== true || typeof raw.title !== "string" ||
        typeof raw.id !== "string" || !/^[a-f0-9-]{36}$/.test(raw.id) ||
        typeof raw.jobUrl !== "string" || raw.jobUrl.toLowerCase() !== `https://jobs.ashbyhq.com/${board.token}/${raw.id}` ||
        typeof raw.descriptionPlain !== "string" || typeof raw.publishedAt !== "string" ||
        !Number.isFinite(Date.parse(raw.publishedAt))) {
      complete = false;
      continue;
    }
    const places = [raw, ...(Array.isArray(raw.secondaryLocations) ? raw.secondaryLocations.filter(isRecord) : [])];
    const location = [...new Set(places.flatMap(place =>
      typeof place.location === "string" && place.location.trim() ? [place.location.trim()] : []))].join(", ");
    const title = raw.title.trim();
    const description = raw.descriptionPlain.trim();
    const postedAt = Date.parse(raw.publishedAt);
    jobs.push({
      id: `ashby:${board.token}:${raw.id}`, title, company: board.company, location, originalURL: raw.jobUrl,
      description, inPoland: places.some(inPoland), updatedAt: postedAt, postedAt, level: experience(title),
      mode: workMode(String(raw.workplaceType)) ?? (raw.isRemote === true ? "Remote" : workMode(title + " " + location)),
      revision: postingRevision({ title, description }),
    });
  }
  return { jobs, complete };
}

export async function fetchBoards() {
  const sources = [
    ...polishBoards,
    ...boards.map(board => ({ key: `greenhouse:${board.token}`, load: () => fetchBoard(board) })),
    ...ashbyBoards.map(board => ({ key: `ashby:${board.token}`, load: () => fetchAshby(board) })),
    ...leverBoards.map(board => ({ key: `lever:${board.token}`, load: () => fetchLever(board) })),
  ];
  return Promise.all(sources.map(async ({ key, load }) => {
    try {
      return { key, ...await load() };
    } catch {
      return { key, jobs: null, complete: false };
    }
  }));
}

type Feed = { jobs: JobPosting[]; partial: boolean };
let cache: { feed: Feed; expiresAt: number } | undefined;
let pending: Promise<Feed> | undefined;

export async function getJobFeed(): Promise<Feed> {
  if (cache && Date.now() < cache.expiresAt) return cache.feed;

  pending ??= (async () => {
    const responses = await fetchBoards();
    const completed = responses.filter((response) => response.jobs !== null);
    if (completed.length === 0) throw new Error("All job boards are unavailable");

    const feed: Feed = {
      jobs: completed.flatMap<JobPosting>((response) => response.jobs ?? []).sort((a, b) =>
        b.updatedAt - a.updatedAt || (a.id < b.id ? -1 : a.id > b.id ? 1 : 0)),
      partial: completed.length !== responses.length,
    };
    const previous = new Map(cache?.feed.jobs.map(job => [job.id, job.firstSeen]));
    const now = Date.now();
    for (const job of feed.jobs) job.firstSeen = previous.get(job.id) ?? job.postedAt ?? now;
    cache = { feed, expiresAt: Date.now() + (feed.partial ? 60_000 : 300_000) };
    return feed;
  })().finally(() => { pending = undefined; });

  return pending;
}
