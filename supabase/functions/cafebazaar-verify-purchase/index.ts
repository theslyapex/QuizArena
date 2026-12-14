import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const PACKAGE_NAME = "ir.alishams.quiz_arena";
const BAZAAR_RSA_PUBLIC_KEY = "MIHNMA0GCSqGSIb3DQEBAQUAA4G7ADCBtwKBrwDPFJkDUxOYCeaiHOegF6zFVOBx4VWxpWUyx74+ZiNn3lrNB2rhk7p3VvA4XLZuDC6p+A0cPP7yok3ckCqkjwaNah8bOUlQ7J6VI3zwVo+Ktu355S80T+PtgXfqxHBi8OssLWZqUaeZKvlXFqiNz7RdQ4gOE3oXnD1W0nGpF2mXVSXGivgYu7qqGC6LaptIaHEvokYsJ+TwsZSRaZUw0speJDLMwIj54GpkMCYAUj0CAwEAAQ==";
const BAZAAR_API_BASE = "https://pardakht.cafebazaar.ir/devapi/v2/api";
const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Cache-Control": "no-store",
};

type BazaarReceipt = Record<string, unknown>;
type BazaarApiResult = { response: Response; data: Record<string, unknown> };

function json(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json; charset=utf-8" },
  });
}

function safeJson(value: string): Record<string, unknown> {
  try {
    const parsed = JSON.parse(value);
    return parsed && typeof parsed === "object" && parsed !== null
      ? parsed as Record<string, unknown>
      : {};
  } catch {
    return {};
  }
}

function decodeBase64(value: string): Uint8Array {
  const normalized = value.replace(/-----BEGIN PUBLIC KEY-----|-----END PUBLIC KEY-----|\s/g, "");
  const binary = atob(normalized);
  return Uint8Array.from(binary, (char) => char.charCodeAt(0));
}

async function verifyBazaarSignature(originalJson: string, signature: string) {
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

function getPishkhanSecret(): string {
  return Deno.env.get("CAFEBAZAAR_PISHKHAN_API_SECRET") ?? "";
}

async function callBazaar(
  path: string,
  method = "GET",
  body?: Record<string, unknown>,
): Promise<BazaarApiResult> {
  const secret = getPishkhanSecret();
  if (!secret) throw new Error("BAZAAR_PISHKHAN_SECRET_MISSING");

  const response = await fetch(BAZAAR_API_BASE + path, {
    method,
    headers: {
      "CAFEBAZAAR-PISHKHAN-API-SECRET": secret,
      "Accept": "application/json",
      ...(body ? { "Content-Type": "application/json" } : {}),
    },
    ...(body ? { body: JSON.stringify(body) } : {}),
  });
  return { response, data: safeJson(await response.text()) };
}

async function validatePurchase(sku: string, token: string): Promise<Record<string, unknown>> {
  const result = await callBazaar(
    "/validate/" + encodeURIComponent(PACKAGE_NAME) +
      "/inapp/" + encodeURIComponent(sku) +
      "/purchases/" + encodeURIComponent(token) + "/",
  );
  if (!result.response.ok) {
    throw new Error("BAZAAR_VALIDATE_FAILED:" + result.response.status + ":" + String(result.data.error ?? ""));
  }
  return result.data;
}

async function consumePurchase(token: string): Promise<boolean> {
  const result = await callBazaar(
    "/consume/" + encodeURIComponent(PACKAGE_NAME) + "/purchases/",
    "POST",
    { token },
  );
  return result.response.ok;
}

function validateBazaarState(
  data: Record<string, unknown>,
  userId: string,
  sku: string,
): number {
  if (Number(data.purchaseState) !== 0) {
    throw new Error("PURCHASE_NOT_COMPLETED");
  }
  if (String(data.developerPayload ?? "") !== "qa-user:" + userId) {
    throw new Error("PURCHASE_ACCOUNT_MISMATCH");
  }
  if (data.productId !== undefined && String(data.productId) !== sku) {
    throw new Error("PURCHASE_PRODUCT_MISMATCH");
  }
  const state = Number(data.consumptionState);
  if (state !== 0 && state !== 1) {
    throw new Error("INVALID_CONSUMPTION_STATE");
  }
  return state;
}

async function preparePurchase(
  admin: ReturnType<typeof createClient>,
  userId: string,
  sku: string,
  token: string,
) {
  const { data, error } = await admin.rpc("prepare_cafebazaar_purchase", {
    p_user_id: userId,
    p_sku: sku,
    p_purchase_token: token,
    p_package_name: PACKAGE_NAME,
  });
  if (error) throw new Error("PURCHASE_PREPARATION_FAILED:" + error.message);
  return data as Record<string, unknown>;
}

async function fulfillPurchase(
  admin: ReturnType<typeof createClient>,
  userId: string,
  sku: string,
  token: string,
  receipt: Record<string, unknown>,
) {
  const { data, error } = await admin.rpc("fulfill_cafebazaar_purchase", {
    p_user_id: userId,
    p_sku: sku,
    p_purchase_token: token,
    p_order_id: String(receipt.orderId ?? ""),
    p_package_name: PACKAGE_NAME,
    p_purchase_time: Number(receipt.purchaseTime ?? 0),
  });
  if (error) throw new Error("PURCHASE_FULFILLMENT_FAILED:" + error.message);
  return data as Record<string, unknown>;
}

async function finishVerifiedPurchase(
  admin: ReturnType<typeof createClient>,
  userId: string,
  sku: string,
  token: string,
  initialValidation: Record<string, unknown>,
) {
  let validation = initialValidation;
  let consumptionState = validateBazaarState(validation, userId, sku);

  // Persist the purchase as pending before consuming it. If the function
  // stops after this point, recoverPending can resume it from the database.
  await preparePurchase(admin, userId, sku, token);

  if (consumptionState === 1) {
    // A failed/ambiguous consume response is resolved by re-validating with
    // Bazaar. We never credit based solely on the client-side receipt.
    await consumePurchase(token).catch(() => false);
    validation = await validatePurchase(sku, token);
    consumptionState = validateBazaarState(validation, userId, sku);
    if (consumptionState !== 0) {
      throw new Error("BAZAAR_CONSUME_NOT_CONFIRMED");
    }
  }

  return await fulfillPurchase(admin, userId, sku, token, validation);
}

async function recoverPending(
  admin: ReturnType<typeof createClient>,
  userId: string,
): Promise<{ recovered: number; pending: number }> {
  const { data: rows, error } = await admin
    .from("purchases")
    .select("provider_purchase_id, store_products!inner(sku)")
    .eq("provider", "cafebazaar")
    .eq("status", "pending")
    .eq("user_id", userId)
    .limit(100);
  if (error) throw new Error("PENDING_PURCHASE_LOOKUP_FAILED:" + error.message);

  let recovered = 0;
  let pending = 0;
  for (const row of rows ?? []) {
    const relation = row.store_products as { sku?: string } | { sku?: string }[] | null;
    const sku = Array.isArray(relation) ? relation[0]?.sku : relation?.sku;
    const token = String(row.provider_purchase_id ?? "");
    if (!sku || !token) {
      pending++;
      continue;
    }
    try {
      const validation = await validatePurchase(sku, token);
      const state = validateBazaarState(validation, userId, sku);
      if (state === 1) {
        await consumePurchase(token).catch(() => false);
        const revalidated = await validatePurchase(sku, token);
        if (validateBazaarState(revalidated, userId, sku) !== 0) {
          pending++;
          continue;
        }
        await fulfillPurchase(admin, userId, sku, token, revalidated);
      } else {
        await fulfillPurchase(admin, userId, sku, token, validation);
      }
      recovered++;
    } catch (error) {
      console.error("Pending Cafe Bazaar purchase recovery failed:", error);
      pending++;
    }
  }
  return { recovered, pending };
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
  if (!getPishkhanSecret()) {
    return json(503, { error: "cafebazaar_pishkhan_secret_not_configured" });
  }

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: authData, error: authError } = await admin.auth.getUser(accessToken);
  if (authError || !authData.user) return json(401, { error: "invalid_session" });
  const userId = authData.user.id;

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json(400, { error: "invalid_json" });
  }

  try {
    if (body.recoverPending === true) {
      const result = await recoverPending(admin, userId);
      return json(200, { status: "recovery_complete", ...result });
    }

    const originalJson = typeof body.originalJson === "string" ? body.originalJson : "";
    const signature = typeof body.dataSignature === "string" ? body.dataSignature : "";
    const submittedToken = typeof body.purchaseToken === "string" ? body.purchaseToken : "";
    const submittedSku = typeof body.sku === "string" ? body.sku : "";

    if (!originalJson || !signature || !submittedToken || !submittedSku) {
      return json(400, { error: "missing_receipt_fields" });
    }

    let receipt: BazaarReceipt;
    try {
      receipt = JSON.parse(originalJson) as BazaarReceipt;
    } catch {
      return json(400, { error: "invalid_purchase_receipt" });
    }

    const signatureIsValid = await verifyBazaarSignature(originalJson, signature);
    if (!signatureIsValid) return json(400, { error: "invalid_bazaar_signature" });

    const receiptToken = String(receipt.purchaseToken ?? receipt.token ?? "");
    const receiptSku = String(receipt.productId ?? "");
    const payload = String(receipt.developerPayload ?? "");

    if (receipt.packageName !== PACKAGE_NAME ||
        receiptSku !== submittedSku ||
        receiptToken !== submittedToken ||
        payload !== "qa-user:" + userId) {
      return json(403, { error: "purchase_receipt_mismatch_or_account_mismatch" });
    }

    const validation = await validatePurchase(submittedSku, submittedToken);
    validateBazaarState(validation, userId, submittedSku);

    if (validation.packageName !== undefined && String(validation.packageName) !== PACKAGE_NAME) {
      return json(400, { error: "bazaar_package_mismatch" });
    }

    const result = await finishVerifiedPurchase(
      admin,
      userId,
      submittedSku,
      submittedToken,
      validation,
    );
    return json(200, result);
  } catch (error) {
    const message = error instanceof Error ? error.message : "purchase_processing_failed";
    console.error("cafebazaar-verify-purchase:", message);
    if (message === "BAZAAR_PISHKHAN_SECRET_MISSING") {
      return json(503, { error: "cafebazaar_pishkhan_secret_not_configured" });
    }
    if (message.startsWith("BAZAAR_VALIDATE_FAILED:")) {
      return json(503, { error: "bazaar_validation_unavailable" });
    }
    if (message.includes("PURCHASE_ACCOUNT_MISMATCH")) {
      return json(403, { error: "purchase_account_mismatch" });
    }
    if (message.includes("PURCHASE_NOT_COMPLETED") ||
        message.includes("PURCHASE_PRODUCT_MISMATCH") ||
        message.includes("INVALID_CONSUMPTION_STATE")) {
      return json(409, { error: "purchase_not_eligible" });
    }
    if (message.includes("BAZAAR_CONSUME_NOT_CONFIRMED")) {
      return json(503, { error: "bazaar_consume_not_confirmed_retry_later" });
    }
    return json(409, { error: "purchase_fulfillment_rejected", detail: message });
  }
});
