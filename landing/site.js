const menu = document.querySelector(".menu");
const links = document.querySelector("#links");
function toggleMenu(open) {
  links.classList.toggle("open", open);
  menu.setAttribute("aria-expanded", open);
}
menu.onclick = () => toggleMenu(!links.classList.contains("open"));
document.addEventListener("click", (event) => {
  if (!menu.contains(event.target)) toggleMenu(false);
});
document.addEventListener("keydown", (event) => {
  if (event.key === "Escape" && links.classList.contains("open")) {
    toggleMenu(false);
    menu.focus();
  }
});

const title = document.querySelector("#step-title");
const copy = document.querySelector("#step-text");
const shot = document.querySelector("#screen");
const tour = document.querySelector("#tour");
const steps = [
  [shot.getAttribute("src"), shot.alt, title.textContent, copy.textContent],
  [
    "assets/05-preferences.png",
    "Location and work mode preferences",
    "Set search preferences",
    "Candidates choose a region and how they want to work. A remote role and an on-site opening can reach different audiences.",
  ],
  [
    "assets/01-jobs.png",
    "Filtered jobs in Poland",
    "Discover an opening",
    "Candidates browse jobs that fit their filters and save promising openings for later.",
  ],
  [
    "assets/02-job-details.png",
    "Job details with match and application tools",
    "Check the fit",
    "Candidates compare requirements with experience from their profile, then review the evidence behind their match score.",
  ],
  [
    "assets/03-resume.png",
    "My Resume profile editor",
    "Prepare an application",
    "Candidates use their profile to tailor a resume and review the PDF. The original listing is where they go to apply.",
  ],
];
let position = 0;
function advance(delta) {
  position = (position + delta + steps.length) % steps.length;
  const [src, alt, heading, body] = steps[position];
  shot.src = src;
  shot.alt = alt;
  title.textContent = heading;
  copy.textContent = body;
  document.querySelector("#position").textContent = position + 1 + " / " + steps.length;
  if (!matchMedia("(prefers-reduced-motion: reduce)").matches) {
    shot.animate([{ opacity: 0.45 }, { opacity: 1 }], { duration: 260 });
  }
}
document.querySelector("#next").onclick = () => advance(1);
document.querySelector("#prev").onclick = () => advance(-1);
tour.addEventListener("keydown", (event) => {
  if (event.key === "ArrowRight") advance(1);
  if (event.key === "ArrowLeft") advance(-1);
});
let start;
tour.addEventListener(
  "touchstart",
  (event) => {
    start = event.touches[0];
  },
  { passive: true },
);
tour.addEventListener("touchend", (event) => {
  const end = event.changedTouches[0];
  const distance = end.clientX - start.clientX;
  if (Math.abs(distance) > Math.max(50, Math.abs(end.clientY - start.clientY)))
    advance(distance < 0 ? 1 : -1);
});

// Draw the woven background only when its bounds change.
const canvas = document.querySelector("#threads");
function draw() {
  const { clientWidth: width, clientHeight: height } = canvas;
  const scale = Math.min(window.devicePixelRatio, 2);
  canvas.width = width * scale;
  canvas.height = height * scale;
  const ctx = canvas.getContext("2d");
  if (!ctx || !width || !height) return;
  const mobile = width <= 740;
  const w = width * (mobile ? 1.8 : 1);
  const h = height * (mobile ? 0.62 : 1);
  ctx.scale(scale, scale);
  ctx.translate(mobile ? -0.44 * w : 0, height - h);
  const haze = ctx.createRadialGradient(0.78 * w, 0.54 * h, 0, 0.78 * w, 0.54 * h, 0.59 * h);
  haze.addColorStop(0, "#939f383f");
  haze.addColorStop(1, "#939f3800");
  ctx.fillStyle = haze;
  ctx.fillRect(0, h - height, w, height);
  const thread = ctx.createLinearGradient(0, 0, w, 0);
  for (const [offset, color] of [
    [0, "#bada4200"],
    [0.32, "#bed74a22"],
    [0.55, "#ddff62bc"],
    [0.82, "#a8b74796"],
    [1, "#d9ff59de"],
  ]) {
    thread.addColorStop(offset, color);
  }
  ctx.strokeStyle = thread;
  ctx.lineWidth = 0.75;
  for (let i = 0; i <= 180; i++) {
    const t = i / 180;
    ctx.globalAlpha = (0.22 + 0.38 * Math.pow(Math.cos(t * Math.PI * 2), 4)) * (0.8 + 0.2 * Math.cos(i * 13));
    ctx.beginPath();
    ctx.moveTo(0, h * (0.78 + 0.22 * t));
    ctx.bezierCurveTo(
      0.29 * w,
      h * (0.75 + 0.39 * t),
      0.4 * w,
      h * (1.21 - 0.48 * t),
      0.57 * w,
      h * (0.63 + 0.19 * t),
    );
    ctx.bezierCurveTo(
      0.74 * w,
      h * (0.05 + 0.86 * t),
      0.91 * w,
      h * (0.88 - 0.69 * t),
      1.08 * w,
      h * (0.06 + 0.27 * t),
    );
    ctx.stroke();
  }
}
new ResizeObserver(draw).observe(canvas);
