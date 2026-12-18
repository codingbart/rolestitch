import { AppStoreServerAPIClient, Environment, SignedDataVerifier, Status } from "@apple/app-store-server-library";
import { readFileSync } from "node:fs";
import { createHash } from "node:crypto";

const bundle = "pl.teczka.app";
const product = bundle + ".pro.monthly";
const { APPLE_ISSUER_ID, APPLE_KEY_ID, APPLE_PRIVATE_KEY, APPLE_APP_ID } = process.env;
const environment = process.env.APPLE_SANDBOX === "1" ? Environment.SANDBOX : Environment.PRODUCTION;
const configured = !!(APPLE_ISSUER_ID && APPLE_KEY_ID && APPLE_PRIVATE_KEY && Number(APPLE_APP_ID));

export function accountToken(owner: string) {
  const bytes = createHash("sha256").update("RoleStitch:" + owner).digest().subarray(0, 16);
  bytes[6] = (bytes[6] & 15) | 0x40;
  bytes[8] = (bytes[8] & 63) | 0x80;
  return bytes.toString("hex").replace(/^(.{8})(.{4})(.{4})(.{4})(.+)$/, "$1-$2-$3-$4-$5");
}

export function canSell() {
  return configured && !!process.env.ANTHROPIC_API_KEY;
}

export async function hasPro(owner: string, receipt: string | undefined) {
  if (!receipt) return false;
  if (!configured) throw new Error("Store unavailable");
  const verifier = new SignedDataVerifier(
    [readFileSync(new URL("../certs/AppleRootCA-G3.cer", import.meta.url))], true,
    environment, bundle, Number(APPLE_APP_ID));
  const purchase = await verifier.verifyAndDecodeTransaction(receipt);
  const token = accountToken(owner);
  if (!purchase.originalTransactionId || purchase.productId !== product ||
      purchase.appAccountToken?.toLowerCase() !== token || purchase.revocationDate) return false;
  const client = new AppStoreServerAPIClient(APPLE_PRIVATE_KEY!.replace(/\\n/g, "\n"),
    APPLE_KEY_ID!, APPLE_ISSUER_ID!, bundle, environment);
  const status = await client.getAllSubscriptionStatuses(purchase.originalTransactionId);
  for (const group of status.data ?? []) {
    for (const item of group.lastTransactions ?? []) {
      if (!item.signedTransactionInfo || item.status !== Status.ACTIVE) continue;
      const current = await verifier.verifyAndDecodeTransaction(item.signedTransactionInfo);
      if (current.productId === product && current.originalTransactionId === purchase.originalTransactionId &&
          current.appAccountToken?.toLowerCase() === token && !current.revocationDate &&
          (current.expiresDate ?? 0) > Date.now()) return true;
    }
  }
  return false;
}
