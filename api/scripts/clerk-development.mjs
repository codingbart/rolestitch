import { existsSync, writeFileSync } from "node:fs";

// Consume fresh Clerk CLI output on stdin. Only the public development key belongs in iOS.
let input = "";
for await (const chunk of process.stdin) input += chunk;
const key = input.match(/^CLERK_PUBLISHABLE_KEY=["']?(pk_test_[a-zA-Z0-9_=-]+)["']?\s*$/m)?.[1];
if (!key) throw new Error("Missing Clerk development publishable key");
const destination = new URL("../../Teczka/Account/ClerkDevelopment.plist", import.meta.url);
const secret = input.match(/^CLERK_SECRET_KEY=["']?(sk_test_[a-zA-Z0-9_-]+)["']?\s*$/m)?.[1];
const domain = Buffer.from(key.slice(8), "base64url").toString().replace(/\$$/, "");
if (!secret || !/^[a-z0-9.-]+$/.test(domain)) throw new Error("Missing development credentials");
const server = new URL("../.env.clerk", import.meta.url);
if (existsSync(server) || existsSync(destination)) throw new Error("Clerk settings already exist");
writeFileSync(server, `CLERK_SECRET_KEY=${secret}\nCLERK_ISSUER=https://${domain}\n`, { flag: "wx", mode: 0o600 });
writeFileSync(destination, `<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>PublishableKey</key><string>${key}</string></dict></plist>
`, { flag: "wx" });
