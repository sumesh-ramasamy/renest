#!/usr/bin/env node
/**
 * Reroom model bake-off: the go/no-go gate for the whole product.
 *
 * Runs the same room photos through the candidate models with the same
 * structure-preservation prompt, and writes an HTML grid for side-by-side
 * judging on the only question that matters: "is this still MY room?"
 *
 * Usage:
 *   export GEMINI_API_KEY=...   # https://aistudio.google.com/apikey
 *   export FAL_KEY=...          # https://fal.ai/dashboard/keys
 *   node bakeoff.mjs ./photos   # a folder of .jpg room photos (10 real ones)
 *
 * Output: ./out/index.html
 */
import { readdir, readFile, writeFile, mkdir } from "node:fs/promises";
import { join, basename, extname } from "node:path";

const PHOTOS_DIR = process.argv[2] ?? "./photos";
const OUT_DIR = "./out";
const STYLE = "Scandinavian";

const PROMPT = [
  `Redesign this room in ${STYLE} interior design style.`,
  "NON-NEGOTIABLE CONSTRAINTS:",
  "- Preserve the exact room architecture: wall positions, windows, doors,",
  "  ceiling, floor plan and radiators exactly as photographed.",
  "- Preserve the exact camera position, angle and perspective.",
  "- The result must be recognizably the SAME ROOM, restyled.",
  "- Photorealistic output, natural lighting consistent with the photo.",
].join("\n");

async function geminiEdit(imageB64, model) {
  const res = await fetch(
    `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-goog-api-key": process.env.GEMINI_API_KEY,
      },
      body: JSON.stringify({
        contents: [
          {
            parts: [
              { inline_data: { mime_type: "image/jpeg", data: imageB64 } },
              { text: PROMPT },
            ],
          },
        ],
      }),
    },
  );
  if (!res.ok) throw new Error(`${model}: ${res.status} ${await res.text()}`);
  const json = await res.json();
  const part = json.candidates?.[0]?.content?.parts?.find(
    (p) => p.inlineData ?? p.inline_data,
  );
  const b64 = part?.inlineData?.data ?? part?.inline_data?.data;
  if (!b64) throw new Error(`${model}: no image returned`);
  return Buffer.from(b64, "base64");
}

async function falRun(endpoint, body) {
  const res = await fetch(`https://fal.run/${endpoint}`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Key ${process.env.FAL_KEY}`,
    },
    body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(`${endpoint}: ${res.status} ${await res.text()}`);
  const json = await res.json();
  const url = json.images?.[0]?.url ?? json.image?.url;
  if (!url) throw new Error(`${endpoint}: no image URL in response`);
  const img = await fetch(url);
  return Buffer.from(await img.arrayBuffer());
}

const CANDIDATES = [
  {
    name: "gemini-2.5-flash-image",
    run: (b64) => geminiEdit(b64, "gemini-2.5-flash-image"),
    enabled: () => !!process.env.GEMINI_API_KEY,
  },
  {
    name: "flux-kontext-dev",
    run: (b64) =>
      falRun("fal-ai/flux-kontext/dev", {
        prompt: PROMPT,
        image_url: `data:image/jpeg;base64,${b64}`,
      }),
    enabled: () => !!process.env.FAL_KEY,
  },
  {
    name: "flux-depth-controlnet",
    run: (b64) =>
      falRun("fal-ai/flux-general/image-to-image", {
        prompt: `${STYLE} interior design, photorealistic. ${PROMPT}`,
        image_url: `data:image/jpeg;base64,${b64}`,
        strength: 0.85,
        controlnets: [
          {
            path: "depth",
            control_image_url: `data:image/jpeg;base64,${b64}`,
            conditioning_scale: 0.7,
          },
        ],
      }),
    enabled: () => !!process.env.FAL_KEY,
  },
];

const photos = (await readdir(PHOTOS_DIR)).filter((f) =>
  [".jpg", ".jpeg", ".png"].includes(extname(f).toLowerCase()),
);
if (photos.length === 0) {
  console.error(`No photos found in ${PHOTOS_DIR}. Add 10 real room photos.`);
  process.exit(1);
}

const active = CANDIDATES.filter((c) => c.enabled());
if (active.length === 0) {
  console.error("Set GEMINI_API_KEY and/or FAL_KEY first.");
  process.exit(1);
}
console.log(
  `Bake-off: ${photos.length} photos x ${active.map((c) => c.name).join(", ")}`,
);

await mkdir(OUT_DIR, { recursive: true });
const rows = [];

for (const photo of photos) {
  const b64 = (await readFile(join(PHOTOS_DIR, photo))).toString("base64");
  const cells = [`<td><img src="../${PHOTOS_DIR}/${photo}"><br>original</td>`];
  for (const candidate of active) {
    const outName = `${basename(photo, extname(photo))}-${candidate.name}.png`;
    try {
      const started = Date.now();
      const buf = await candidate.run(b64);
      await writeFile(join(OUT_DIR, outName), buf);
      const secs = ((Date.now() - started) / 1000).toFixed(1);
      cells.push(`<td><img src="${outName}"><br>${candidate.name} (${secs}s)</td>`);
      console.log(`  ok  ${photo} x ${candidate.name} (${secs}s)`);
    } catch (err) {
      cells.push(`<td class="fail">${candidate.name} FAILED<br>${err.message}</td>`);
      console.error(`  FAIL ${photo} x ${candidate.name}: ${err.message}`);
    }
  }
  rows.push(`<tr>${cells.join("")}</tr>`);
}

await writeFile(
  join(OUT_DIR, "index.html"),
  `<!doctype html><meta charset="utf-8"><title>Reroom bake-off</title>
<style>
  body{font-family:system-ui;margin:20px}
  td{padding:8px;vertical-align:top;text-align:center;font-size:12px}
  img{width:280px;border-radius:8px}
  .fail{color:#b00;max-width:280px}
</style>
<h1>Reroom bake-off</h1>
<p>Judge each row on ONE question: is this still the same room?
(walls, windows, doors, camera angle)</p>
<table>${rows.join("\n")}</table>`,
);
console.log(`\nDone. Open ${OUT_DIR}/index.html and judge.`);
