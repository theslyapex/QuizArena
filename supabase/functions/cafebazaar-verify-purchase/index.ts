import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const PACKAGE_NAME = "ir.alishams.quiz_arena";
const BAZAAR_RSA_PUBLIC_KEY = "MIHNMA0GCSqGSIb3DQEBAQUAA4G7ADCBtwKBrwDPFJkDUxOYCeaiHOegF6zFVOBx4VWxpWUyx74+ZiNn3lrNB2rhk7p3VvA4XLZuDC6p+A0cPP7yok3ckCqkjwaNah8bOUlQ7J6VI3zwVo+Ktu355S80T+PtgXfqxHBi8OssLWZqUaeZKvlXFqiNz7RdQ4gOE3oXnD1W0nGpF2mXVSXGivgYu7qqGC6LaptIaHEvokYsJ+TwsZSRaZUw0speJDLMwIj54GpkMCYAUj0CAwEAAQ==";
const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function decodeBase64(value: string): Uint8Array {
  const normalized = value.replace(/-----BEGIN PUBLIC KEY-----|-----END PUBLIC KEY-----|\s/g, "");
  const binary = atob(normalized);
  return Uint8Array.from(binary, (char) => char.charCodeAt(0));
}

async function verifyBazaarSignature(originalJson: string, signature: string) {
  if (!BAZAAR_RSA_PUBLIC_KEY.trim()) {
    throw new Error("BAZAAR_RSA_PUBLIC_KEY is not configured on the server");
  }
  const key = await crypto.subtle.importKey(
    "spki",
    decodeBase64(BAZAAR_RSA_PUBLIC_KEY),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-1" },
    false,
    ["verify"],
  );
  return await crypto.subtle.verify(
    { name: "RSASSA-PKCS1-v1_5" },
    key,
    decodeBase64(signature),
    new TextEncoder().encode(originalJson),
  );
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json(405, { error: "method_not_allowed" });

  const authorization = req.headers.get("Authorization") ?? "";
  const accessToken = authorization.replace(/^Bearer\s+/i, "");
  if (!accessToken) return json(401, { error: "authentication_required" });

  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (!supabaseUrl || !serviceRoleKey) {
    return json(500, { error: "server_configuration_error" });
  }

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: authData, error: authError } = await admin.auth.getUser(accessToken);
  if (authError || !authData.user) return json(401, { error: "invalid_session" });

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json(400, { error: "invalid_json" });
  }

  const originalJson = typeof body.originalJson === "string" ? body.originalJson : "";
  const signature = typeof body.dataSignature === "string" ? body.dataSignature : "";
  const submittedToken = typeof body.purchaseToken === "string" ? body.purchaseToken : "";
  const submittedSku = typeof body.sku === "string" ? body.sku : "";

  if (!originalJson || !signature || !submittedToken || !submittedSku) {
    return json(400, { error: "missing_receipt_fields" });
  }

  let receipt: Record<string, unknown>;
  try {
    receipt = JSON.parse(originalJson);
  } catch {
    return json(400, { error: "invalid_purchase_receipt" });
  }

  try {
    const signatureIsValid = await verifyBazaarSignature(originalJson, signature);
    if (!signatureIsValid) return json(400, { error: "invalid_bazaar_signature" });
  } catch (error) {
    const message = error instanceof Error ? error.message : "signature_verification_failed";
    const status = message.includes("not configured") ? 503 : 400;
    return json(status, { error: message });
  }

  const receiptPackage = receipt.packageName;
  const receiptSku = receipt.productId;
  const receiptToken = receipt.purchaseToken ?? receipt.token;
  const purchaseState = Number(receipt.purchaseState);

  if (receiptPackage !== PACKAGE_NAME ||
      receiptSku !== submittedSku ||
      receiptToken !== submittedToken ||
      purchaseState !== 0) {
    return json(400, { error: "purchase_receipt_mismatch_or_not_purchased" });
  }

  const payload = typeof receipt.developerPayload === "string"
    ? receipt.developerPayload
    : "";
  if (payload.startsWith("qa-user:") && payload !== `qa-user:${authData.user.id}`) {
    return json(403, { error: "purchase_account_mismatch" });
  }

  const { data, error } = await admin.rpc("fulfill_cafebazaar_purchase", {
    p_user_id: authData.user.id,
    p_sku: submittedSku,
    p_purchase_token: submittedToken,
    p_order_id: String(receipt.orderId ?? ""),
    p_package_name: String(receiptPackage),
    p_purchase_time: Number(receipt.purchaseTime ?? 0),
  });

  if (error) {
    return json(409, { error: "purchase_fulfillment_rejected", detail: error.message });
  }

  return json(200, data as Record<string, unknown>);
});
