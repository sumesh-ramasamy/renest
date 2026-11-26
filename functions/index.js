/**
 * Reroom backend.
 *
 * generateDesign: the only path that spends money. Credit accounting is
 * transactional and server-side; the client can never mint credits or
 * reach the image model directly.
 *
 * Deploy: firebase deploy --only functions
 * Secret: firebase functions:secrets:set GEMINI_API_KEY
 */
import { randomUUID, createHash } from "node:crypto";
import { initializeApp } from "firebase-admin/app";
import { getFirestore, FieldValue } from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";
import { onCall, onRequest, HttpsError } from "firebase-functions/v2/https";
import { defineSecret } from "firebase-functions/params";
import { getAuth } from "firebase-admin/auth";

initializeApp();

const GEMINI_API_KEY = defineSecret("GEMINI_API_KEY");

// Primary model per bake-off default. Swap here if FLUX wins.
const MODEL = "gemini-2.5-flash-image";
const FREE_CREDITS = 3;

/**
 * Public download URL via Firebase download token: works with the
 * default service account (getSignedUrl would need extra IAM setup).
 */
async function downloadUrl(file) {
  const [meta] = await file.getMetadata();
  let token = meta.metadata?.firebaseStorageDownloadTokens?.split(",")[0];
  if (!token) {
    token = randomUUID();
    await file.setMetadata({
      metadata: { firebaseStorageDownloadTokens: token },
    });
  }
  return (
    `https://firebasestorage.googleapis.com/v0/b/${file.bucket.name}` +
    `/o/${encodeURIComponent(file.name)}?alt=media&token=${token}`
  );
}

/** Fidelity level -> hard constraints handed to the model. */
function fidelityInstruction(fidelity) {
  switch (fidelity) {
    case "restyle":
      return (
        "STRICT: Keep every piece of furniture in its current position. " +
        "Only change colors, materials, textiles, wall paint and small " +
        "decor. Do not move, add or remove furniture."
      );
    case "reimagine":
      return (
        "You may replace furniture and decor freely and take creative " +
        "liberties with the design."
      );
    case "redesign":
    default:
      return (
        "You may replace furniture and decor, but keep placement sensible " +
        "for the existing room layout."
      );
  }
}

function buildPrompt({ roomType, style, fidelity, customPrompt, refinement }) {
  return [
    `Redesign this ${roomType} in ${style} interior design style.`,
    "NON-NEGOTIABLE CONSTRAINTS:",
    "- Preserve the exact room architecture: wall positions, windows,",
    "  doors, ceiling, floor plan and radiators exactly as photographed.",
    "- Preserve the exact camera position, angle and perspective.",
    "- The result must be recognizably the SAME ROOM, restyled.",
    "- Photorealistic output, natural lighting consistent with the photo.",
    fidelityInstruction(fidelity),
    customPrompt ? `User request: ${customPrompt}` : "",
    refinement
      ? "IMPORTANT: A previous attempt missed the mark. Apply these " +
        `adjustments this time: ${refinement}`
      : "",
  ]
    .filter(Boolean)
    .join("\n");
}

/**
 * Extracts actionable notes from a generated design: wall/major paint
 * colors (with hex), key furniture pieces, and one styling tip.
 * Uses the cheap text model; costs a fraction of a cent.
 */
async function extractDesignNotes(imageB64) {
  const response = await fetch(
    `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent`,
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-goog-api-key": GEMINI_API_KEY.value(),
      },
      body: JSON.stringify({
        contents: [
          {
            parts: [
              {
                inline_data: { mime_type: "image/png", data: imageB64 },
              },
              {
                text:
                  "Analyze this interior design render. Return STRICT " +
                  "JSON only, no markdown: " +
                  '{"palette":[{"name":"short paint color name","hex":"#RRGGBB"}],' +
                  '"pieces":["item"],"tip":"one practical styling tip"} ' +
                  "with 3-4 palette colors (walls and dominant tones) and " +
                  "4-6 key furniture/decor pieces (short names).",
              },
            ],
          },
        ],
        generationConfig: { responseMimeType: "application/json" },
      }),
    },
  );
  if (!response.ok) return null;
  const payload = await response.json();
  const text = payload.candidates?.[0]?.content?.parts?.[0]?.text;
  if (!text) return null;
  const notes = JSON.parse(text);
  if (!Array.isArray(notes.palette) || !Array.isArray(notes.pieces)) {
    return null;
  }
  return {
    palette: notes.palette.slice(0, 4),
    pieces: notes.pieces.slice(0, 6),
    tip: typeof notes.tip === "string" ? notes.tip : null,
  };
}

export const generateDesign = onCall(
  {
    secrets: [GEMINI_API_KEY],
    timeoutSeconds: 120,
    memory: "512MiB",
    // enforceAppCheck: true, // enable once App Check is registered
  },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) throw new HttpsError("unauthenticated", "Sign in required.");

    const {
      designId,
      beforePath,
      roomType,
      style,
      fidelity,
      customPrompt,
      retryOf,
      deviceId,
      refinement,
    } = request.data ?? {};
    if (!designId || !beforePath || !beforePath.startsWith(`uploads/${uid}/`)) {
      throw new HttpsError("invalid-argument", "Bad request.");
    }

    const db = getFirestore();
    const userRef = db.doc(`users/${uid}`);

    // Free-credit abuse guard: free credits are granted once per DEVICE,
    // not once per (re-creatable) anonymous account. Only the sha256 of
    // the device id is ever stored.
    const deviceRef =
      deviceId && deviceId !== "unknown"
        ? db.doc(
            `devices/${createHash("sha256").update(String(deviceId)).digest("hex")}`,
          )
        : null;

    // The first retry of a design is free: a bad result should never
    // cost a credit. Checked and consumed transactionally.
    // Otherwise reserve a credit up front; refund on any failure below.
    // First-ever call seeds the user doc with the free credits,
    // so there is no signup trigger to race against.
    let usedFreeRetry = false;
    await db.runTransaction(async (tx) => {
      // Firestore requires all reads before any write.
      const retryRef = retryOf
        ? db.doc(`users/${uid}/designs/${retryOf}`)
        : null;
      const retrySnap = retryRef ? await tx.get(retryRef) : null;
      const snap = await tx.get(userRef);
      const deviceSnap =
        !snap.exists && deviceRef ? await tx.get(deviceRef) : null;

      if (retrySnap?.exists && !(retrySnap.get("retryUsed") ?? false)) {
        tx.update(retryRef, { retryUsed: true });
        usedFreeRetry = true;
        return;
      }

      let credits;
      if (snap.exists) {
        credits = snap.get("credits") ?? 0;
      } else {
        const deviceAlreadyUsed = deviceSnap?.exists ?? false;
        credits = deviceAlreadyUsed ? 0 : FREE_CREDITS;
        if (!deviceAlreadyUsed && deviceRef) {
          tx.set(deviceRef, {
            uid,
            at: FieldValue.serverTimestamp(),
          });
        }
      }

      if (credits < 1) {
        throw new HttpsError(
          "resource-exhausted",
          snap.exists
            ? "Out of credits."
            : "Free designs were already used on this device.",
        );
      }
      tx.set(
        userRef,
        {
          credits: credits - 1,
          ...(snap.exists ? {} : { createdAt: FieldValue.serverTimestamp() }),
        },
        { merge: true },
      );
    });

    try {
      const bucket = getStorage().bucket();
      const [imageBytes] = await bucket.file(beforePath).download();

      const response = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent`,
        {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            "x-goog-api-key": GEMINI_API_KEY.value(),
          },
          body: JSON.stringify({
            contents: [
              {
                parts: [
                  {
                    inline_data: {
                      mime_type: "image/jpeg",
                      data: imageBytes.toString("base64"),
                    },
                  },
                  {
                    text: buildPrompt({
                      roomType,
                      style,
                      fidelity,
                      customPrompt,
                      refinement,
                    }),
                  },
                ],
              },
            ],
          }),
        },
      );

      if (!response.ok) {
        throw new Error(`Model error ${response.status}: ${await response.text()}`);
      }

      const payload = await response.json();
      const imagePart = payload.candidates?.[0]?.content?.parts?.find(
        (p) => p.inlineData ?? p.inline_data,
      );
      const b64 =
        imagePart?.inlineData?.data ?? imagePart?.inline_data?.data;
      if (!b64) {
        // Distinguish safety blocks (actionable by the user) from
        // generic failures. Credit is refunded either way below.
        const finishReason = payload.candidates?.[0]?.finishReason;
        const blockReason = payload.promptFeedback?.blockReason;
        if (finishReason === "SAFETY" || blockReason) {
          throw new HttpsError(
            "failed-precondition",
            "This photo couldn't be designed. Photos with people or " +
              "pets are sometimes blocked: try one showing just the room.",
          );
        }
        throw new Error("No image in model response.");
      }

      const afterPath = `designs/${uid}/${designId}-after.png`;
      const afterFile = bucket.file(afterPath);
      await afterFile.save(Buffer.from(b64, "base64"), {
        contentType: "image/png",
      });

      const beforeUrl = await downloadUrl(bucket.file(beforePath));
      const afterUrl = await downloadUrl(afterFile);

      // Turn the picture into a plan: palette, key pieces, one tip.
      // Non-fatal: a design without notes is still a design.
      const notes = await extractDesignNotes(b64).catch(() => null);

      const design = {
        beforeUrl,
        afterUrl,
        roomType,
        style,
        createdAt: new Date().toISOString(),
        // A design produced by a free retry cannot seed another free
        // retry, otherwise one credit buys an infinite retry chain.
        retryUsed: usedFreeRetry,
        ...(notes ? { notes } : {}),
      };
      await db.doc(`users/${uid}/designs/${designId}`).set(design);
      return design;
    } catch (err) {
      // "Failed generations are never charged": give back whatever was
      // spent, whether that was a credit or the design's free retry.
      if (usedFreeRetry) {
        await db
          .doc(`users/${uid}/designs/${retryOf}`)
          .update({ retryUsed: false })
          .catch(() => {});
      } else {
        await userRef.update({ credits: FieldValue.increment(1) });
      }
      if (err instanceof HttpsError) throw err;
      console.error("generateDesign failed", err);
      throw new HttpsError(
        "internal",
        "Generation failed. Your credit was refunded.",
      );
    }
  },
);

/**
 * Full data deletion: Storage files, Firestore docs, auth user.
 * The store listing promise "data can be deleted" is this function.
 */
export const deleteMyData = onCall(
  { timeoutSeconds: 120, memory: "256MiB" },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) throw new HttpsError("unauthenticated", "Sign in required.");

    const bucket = getStorage().bucket();
    await bucket.deleteFiles({ prefix: `uploads/${uid}/` });
    await bucket.deleteFiles({ prefix: `designs/${uid}/` });

    const db = getFirestore();
    await db.recursiveDelete(db.doc(`users/${uid}`));

    await getAuth().deleteUser(uid);
    return { ok: true };
  },
);

/**
 * RevenueCat -> credits. Configure in the RevenueCat dashboard:
 * Integrations -> Webhooks -> this function's URL, and set the
 * Authorization header to the RC_WEBHOOK_AUTH secret value.
 * Credits are granted here, server-side, never by the client.
 */
// ---- REVENUECAT: uncomment this whole block once the account exists ----
// 1. openssl rand -hex 24 | firebase functions:secrets:set RC_WEBHOOK_AUTH --project <your-project> --data-file=-
// 2. Remove the /* */ around the block below
// 3. firebase deploy --only functions:revenuecatWebhook --project <your-project>
// 4. RevenueCat dashboard -> Integrations -> Webhooks: paste function URL
//    + the same token in the Authorization header field.
const RC_WEBHOOK_AUTH = defineSecret("RC_WEBHOOK_AUTH");

const CREDITS_BY_PRODUCT = {
  renest_credits_10: 10,
  renest_credits_30: 30,
  renest_credits_100: 100,
};

export const revenuecatWebhook = onRequest(
  { secrets: [RC_WEBHOOK_AUTH], memory: "256MiB" },
  async (req, res) => {
    if (req.headers.authorization !== RC_WEBHOOK_AUTH.value()) {
      res.status(401).send("unauthorized");
      return;
    }
    const event = req.body?.event;
    const type = event?.type;
    const uid = event?.app_user_id;
    const productId = event?.product_id;
    const credits = CREDITS_BY_PRODUCT[productId];

    // Consumable purchases arrive as NON_RENEWING_PURCHASE or
    // INITIAL_PURCHASE depending on store configuration.
    const isPurchase =
      type === "NON_RENEWING_PURCHASE" || type === "INITIAL_PURCHASE";

    if (isPurchase && uid && credits) {
      // Idempotency: RevenueCat retries webhooks; event.id is unique.
      const db = getFirestore();
      const eventRef = db.doc(`rcEvents/${event.id}`);
      await db.runTransaction(async (tx) => {
        const seen = await tx.get(eventRef);
        if (seen.exists) return;
        tx.set(eventRef, {
          uid,
          productId,
          at: FieldValue.serverTimestamp(),
        });
        tx.set(
          db.doc(`users/${uid}`),
          { credits: FieldValue.increment(credits) },
          { merge: true },
        );
      });
      console.log(`Granted ${credits} credits to ${uid} (${productId})`);
    }
    res.status(200).send("ok");
  },
);

/** Delete one design: Firestore doc + both stored images. */
export const deleteDesign = onCall(
  { timeoutSeconds: 30, memory: "256MiB" },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) throw new HttpsError("unauthenticated", "Sign in required.");
    const { designId } = request.data ?? {};
    if (!designId || typeof designId !== "string") {
      throw new HttpsError("invalid-argument", "designId required.");
    }

    const bucket = getStorage().bucket();
    await Promise.all([
      bucket.file(`designs/${uid}/${designId}-after.png`).delete()
        .catch(() => {}),
      bucket.file(`uploads/${uid}/${designId}-before.jpg`).delete()
        .catch(() => {}),
      getFirestore().doc(`users/${uid}/designs/${designId}`).delete(),
    ]);
    return { ok: true };
  },
);
