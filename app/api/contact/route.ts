import { createHmac, timingSafeEqual } from "node:crypto";
import { NextRequest, NextResponse } from "next/server";

// --- Rate limiting (in-memory, per IP, 5 requests per minute) ---
interface RateLimitEntry {
  count: number;
  resetAt: number;
}

const rateLimitMap = new Map<string, RateLimitEntry>();
const RATE_LIMIT_MAX = 5;
const RATE_LIMIT_WINDOW_MS = 60_000;

function isRateLimited(ip: string): boolean {
  const now = Date.now();
  const entry = rateLimitMap.get(ip);

  if (!entry || now > entry.resetAt) {
    rateLimitMap.set(ip, { count: 1, resetAt: now + RATE_LIMIT_WINDOW_MS });
    return false;
  }

  if (entry.count >= RATE_LIMIT_MAX) {
    return true;
  }

  rateLimitMap.set(ip, { ...entry, count: entry.count + 1 });
  return false;
}

// --- Input sanitization ---
function sanitizeString(value: unknown, maxLength = 1000): string {
  if (typeof value !== "string") return "";
  return value
    .trim()
    .slice(0, maxLength)
    .replace(/[<>]/g, "");
}

// Single-line fields: also drop line breaks so nothing spills into headers.
function sanitizeLine(value: unknown, maxLength: number): string {
  return sanitizeString(value, maxLength).replace(/[\r\n]+/g, " ");
}

function isValidEmail(email: string): boolean {
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email);
}

function escapeHtml(value: string): string {
  return value
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

// --- Spam protection ---
// The contact page asks GET /api/contact for a signed timestamp when it loads
// and sends it back with the form. Submissions without a valid token, sent
// faster than a person could type, or with the hidden "website" field filled
// in are treated as bots.
const MIN_FILL_MS = 3_000;
const MAX_TOKEN_AGE_MS = 24 * 60 * 60 * 1000;

function tokenSecret(): string {
  return (
    process.env.CONTACT_FORM_SECRET ??
    process.env.RESEND_API_KEY ??
    "voma-contact-form"
  );
}

function sign(timestamp: string): string {
  return createHmac("sha256", tokenSecret())
    .update(`contact-form:${timestamp}`)
    .digest("hex");
}

function createToken(): string {
  const timestamp = Date.now().toString();
  return `${timestamp}.${sign(timestamp)}`;
}

// Returns the token's age in ms, or null if the token is missing or forged.
function tokenAge(token: unknown): number | null {
  if (typeof token !== "string") return null;
  const [timestamp, signature] = token.split(".");
  if (!timestamp || !signature || !/^\d{10,16}$/.test(timestamp)) return null;
  const expected = Buffer.from(sign(timestamp), "hex");
  const given = Buffer.from(signature, "hex");
  if (given.length !== expected.length || !timingSafeEqual(given, expected)) {
    return null;
  }
  return Date.now() - Number(timestamp);
}

// Patterns seen in the junk inquiries: a message with no words at all (just
// digits), Gmail addresses padded with extra dots, or a pile of links.
function spamReason(email: string, message: string): string | null {
  if (!/[A-Za-z\u00C0-\u024F]/.test(message)) return "message has no words";
  const [local, domain] = email.toLowerCase().split("@");
  if (
    (domain === "gmail.com" || domain === "googlemail.com") &&
    (local.match(/\./g)?.length ?? 0) >= 3 &&
    message.length < 40
  ) {
    return "dotted Gmail address with a very short message";
  }
  if ((message.match(/https?:\/\//gi)?.length ?? 0) > 3) {
    return "too many links";
  }
  return null;
}

// Bots get the same answer as a real sender so they don't learn to adapt.
function fakeSuccess() {
  return NextResponse.json({ success: true }, { status: 200 });
}

// --- Token endpoint ---
export async function GET(request: NextRequest) {
  // Reading the request keeps this handler dynamic, so every visitor gets a
  // fresh timestamp.
  void request.headers.get("user-agent");
  return NextResponse.json(
    { token: createToken() },
    { headers: { "Cache-Control": "no-store, max-age=0" } }
  );
}

// --- Route handler ---
export async function POST(request: NextRequest) {
  // IP-based rate limiting
  const ip =
    request.headers.get("x-forwarded-for")?.split(",")[0]?.trim() ??
    request.headers.get("x-real-ip") ??
    "unknown";

  if (isRateLimited(ip)) {
    return NextResponse.json(
      { error: "Too many requests. Please wait a moment and try again." },
      { status: 429 }
    );
  }

  // Parse body
  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return NextResponse.json(
      { error: "Invalid request body." },
      { status: 400 }
    );
  }

  if (typeof body !== "object" || body === null) {
    return NextResponse.json({ error: "Invalid request." }, { status: 400 });
  }

  const raw = body as Record<string, unknown>;

  // Honeypot: a hidden field people never see. Anything in it means a bot.
  if (typeof raw.website === "string" && raw.website.trim() !== "") {
    console.warn("[contact/route] Dropped bot submission: honeypot filled", {
      ip,
    });
    return fakeSuccess();
  }

  // Timing token from the page load.
  const age = tokenAge(raw.token);
  if (age === null || age > MAX_TOKEN_AGE_MS || age < -60_000) {
    return NextResponse.json(
      { error: "This form expired. Please refresh the page and try again." },
      { status: 400 }
    );
  }
  if (age < MIN_FILL_MS) {
    console.warn("[contact/route] Dropped bot submission: sent too fast", {
      ip,
      ms: age,
    });
    return fakeSuccess();
  }

  // Sanitize inputs
  const name = sanitizeLine(raw.name, 100);
  const email = sanitizeLine(raw.email, 200);
  const phone = sanitizeLine(raw.phone, 30);
  const projectType = sanitizeLine(raw.projectType, 100);
  const budget = sanitizeLine(raw.budget, 50);
  const message = sanitizeString(raw.message, 5000);

  // Validate required fields
  if (!name) {
    return NextResponse.json({ error: "Name is required." }, { status: 422 });
  }
  if (!email || !isValidEmail(email)) {
    return NextResponse.json(
      { error: "A valid email address is required." },
      { status: 422 }
    );
  }
  if (!projectType) {
    return NextResponse.json(
      { error: "Project type is required." },
      { status: 422 }
    );
  }
  if (!message) {
    return NextResponse.json(
      { error: "Message is required." },
      { status: 422 }
    );
  }

  const reason = spamReason(email, message);
  if (reason) {
    // Logged so a real inquiry caught by mistake can still be found in the
    // Vercel logs.
    console.warn(`[contact/route] Dropped likely spam: ${reason}`, {
      ip,
      name,
      email,
      message: message.slice(0, 200),
    });
    return fakeSuccess();
  }

  // Send email via Resend (https://resend.com) — set RESEND_API_KEY in Vercel.
  const resendApiKey = process.env.RESEND_API_KEY;
  const contactEmail = process.env.CONTACT_EMAIL ?? "Mark10aston@gmail.com";
  // Optional CC recipients — comma-separated list in CONTACT_CC (e.g. for
  // keeping the site owner copied on every inquiry).
  const ccList = (process.env.CONTACT_CC ?? "")
    .split(",")
    .map((addr) => addr.trim())
    .filter(Boolean);
  // Resend's shared test sender works out of the box (deliverable only to the
  // account owner's address). Set CONTACT_FROM to a verified-domain address for
  // production sending to any recipient.
  const fromAddress =
    process.env.CONTACT_FROM ?? "VOMA Website <onboarding@resend.dev>";

  if (!resendApiKey) {
    return NextResponse.json(
      { error: "Mail service is not configured." },
      { status: 503 }
    );
  }

  const emailBody = `
New booking inquiry from The Voice of Mark Aston website.

---

Name:          ${name}
Email:         ${email}
Phone:         ${phone || "Not provided"}
Project Type:  ${projectType}
Budget:        ${budget || "Not specified"}

Message:
${message}

---

Submitted from IP: ${ip}
`.trim();

  const h = {
    name: escapeHtml(name),
    email: escapeHtml(email),
    phone: escapeHtml(phone || "Not provided"),
    projectType: escapeHtml(projectType),
    budget: escapeHtml(budget || "Not specified"),
    message: escapeHtml(message),
    ip: escapeHtml(ip),
  };

  const htmlBody = `
<!DOCTYPE html>
<html>
<head><meta charset="UTF-8"></head>
<body style="font-family: Georgia, serif; max-width: 600px; margin: 0 auto; padding: 32px; color: #111111;">
  <div style="border-bottom: 2px solid #1A3A5C; padding-bottom: 16px; margin-bottom: 24px;">
    <h1 style="font-size: 20px; color: #1A3A5C; margin: 0;">New Booking Inquiry</h1>
    <p style="font-size: 13px; color: #6B7280; margin: 4px 0 0;">The Voice of Mark Aston</p>
  </div>

  <table style="width: 100%; border-collapse: collapse; font-size: 14px; margin-bottom: 24px;">
    <tr><td style="padding: 8px 0; color: #6B7280; width: 120px; vertical-align: top;">Name</td><td style="padding: 8px 0; font-weight: 600;">${h.name}</td></tr>
    <tr><td style="padding: 8px 0; color: #6B7280; vertical-align: top;">Email</td><td style="padding: 8px 0;"><a href="mailto:${h.email}" style="color: #1A3A5C;">${h.email}</a></td></tr>
    <tr><td style="padding: 8px 0; color: #6B7280; vertical-align: top;">Phone</td><td style="padding: 8px 0;">${h.phone}</td></tr>
    <tr><td style="padding: 8px 0; color: #6B7280; vertical-align: top;">Project Type</td><td style="padding: 8px 0;">${h.projectType}</td></tr>
    <tr><td style="padding: 8px 0; color: #6B7280; vertical-align: top;">Budget</td><td style="padding: 8px 0;">${h.budget}</td></tr>
  </table>

  <div style="border-top: 1px solid #E5E5E5; padding-top: 16px;">
    <p style="color: #6B7280; font-size: 12px; margin-bottom: 8px; text-transform: uppercase; letter-spacing: 0.1em;">Message</p>
    <p style="font-size: 14px; line-height: 1.7; white-space: pre-wrap;">${h.message}</p>
  </div>

  <div style="margin-top: 32px; padding-top: 16px; border-top: 1px solid #E5E5E5; font-size: 11px; color: #9CA3AF;">
    Submitted from IP: ${h.ip}
  </div>
</body>
</html>
`.trim();

  try {
    const res = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${resendApiKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        from: fromAddress,
        to: [contactEmail],
        ...(ccList.length > 0 ? { cc: ccList } : {}),
        reply_to: email,
        subject: `New Booking Inquiry — ${name} (${projectType})`,
        text: emailBody,
        html: htmlBody,
      }),
    });

    if (!res.ok) {
      const detail = await res.text().catch(() => "");
      throw new Error(
        `Resend returned ${res.status}${detail ? `: ${detail}` : ""}`
      );
    }

    return NextResponse.json({ success: true }, { status: 200 });
  } catch (err: unknown) {
    console.error("[contact/route] Failed to send email:", err);
    return NextResponse.json(
      {
        error:
          "Sorry, your message couldn't be sent. Please try again in a few minutes.",
      },
      { status: 500 }
    );
  }
}
