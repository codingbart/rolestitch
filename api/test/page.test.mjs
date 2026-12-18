import test from "node:test";
import assert from "node:assert/strict";
import { jobPage } from "../src/page.ts";

const jobs = Array.from({length: 65}, (_, index) => ({
  id: "job:" + String(index).padStart(2, "0"), updatedAt: index < 45 ? 100 : 90,
  title: index === 64 ? "Front-End Developer" : "Backend Developer",
  company: "Example", location: "Kraków", inPoland: index >= 60, description: "Private to detail",
}));

test("page boundaries handle timestamp ties and a removed cursor job", () => {
  const first = jobPage(jobs, new URLSearchParams());
  assert.equal(first.total, 65);
  assert.equal(first.jobs.length, 30);
  assert.ok(!("description" in first.jobs[0]));
  const second = jobPage(jobs.filter(j => j.id !== first.jobs.at(-1).id), new URLSearchParams({ cursor: first.nextCursor }));
  const third = jobPage(jobs, new URLSearchParams({ cursor: second.nextCursor }));
  assert.equal(third.nextCursor, null);
  assert.deepEqual([...first.jobs, ...second.jobs, ...third.jobs].map(j => j.id), jobs.map(j => j.id));
});

test("region, search and multiple specialties apply before slicing", () => {
  const params = new URLSearchParams("region=poland&q=krakow&specialty=Frontend&specialty=Backend&limit=2");
  assert.equal(jobPage(jobs, params).total, 5);
  params.set("specialty", "Frontend");
  assert.equal(jobPage(jobs, params).jobs[0].id, "job:64");
  params.set("region", "international");
  assert.equal(jobPage(jobs, params).total, 0);
});

test("rejects malformed queries", () => {
  for (const q of ["limit=0", "limit=101", "cursor=bad", "specialty=unknown", "region=none"]) {
    assert.equal(jobPage(jobs, new URLSearchParams(q)), undefined);
  }
});

test("advanced filters apply before pagination and keep global company options", () => {
  const recent = Date.now() - 3_600_000;
  const data = jobs.map((job, i) => ({
    ...job, company: i === 1 ? "Other" : "Example", level: i === 2 ? "Junior" : "Senior",
    mode: i === 3 ? "Hybrid" : "Remote", postedAt: i === 4 ? null : i === 5 ? recent - 86400000 : recent,
  }));
  const query = new URLSearchParams("level=Senior&mode=Remote&company=Example&days=1&limit=1");
  const first = jobPage(data, query);
  assert.equal(first.total, 60);
  assert.deepEqual(first.companies, ["Example", "Other"]);
  query.set("cursor", first.nextCursor);
  assert.equal(jobPage(data, query).jobs[0].id, data[6].id);
  for (const q of ["days=-1", "mode=unknown", "level=unknown", "company="]) {
    assert.equal(jobPage(data, new URLSearchParams(q)), undefined);
  }
});
