import { verifyToken } from "@clerk/backend";

type SessionConfig = {
  secretKey?: string;
  jwtKey?: string;
  issuer?: string;
  webOrigins: string[];
};

const config: SessionConfig = {
  secretKey: process.env.CLERK_SECRET_KEY,
  issuer: process.env.CLERK_ISSUER,
  webOrigins: (process.env.CLERK_WEB_ORIGINS ?? "").split(",").map(s => s.trim()).filter(Boolean),
};

export async function authenticate(authorization?: string, options = config) {
  const match = /^Bearer ([^\s]+)$/i.exec(authorization ?? "");
  if (!match) return { status: 401 as const };
  if (!options.secretKey && !options.jwtKey) return { status: 503 as const };

  try {
    const claims = await verifyToken(match[1], {
      secretKey: options.secretKey,
      jwtKey: options.jwtKey,
      issuer: options.issuer,
    });
    // Native sessions may omit azp. Browser origins must be explicitly trusted.
    if (!claims.sub || !claims.sid || claims.sts === "pending" ||
        (claims.azp && !options.webOrigins.includes(claims.azp))) {
      return { status: 401 as const };
    }
    return { status: 200 as const, userId: claims.sub };
  } catch {
    return { status: 401 as const };
  }
}
