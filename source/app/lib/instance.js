const METADATA_BASE = "http://169.254.169.254";
const cacheTtlMs = 5 * 60 * 1000;

let cached = null;
let cachedAt = 0;

async function metadata(path) {
  const tokenResponse = await fetch(`${METADATA_BASE}/latest/api/token`, {
    method: "PUT",
    headers: { "X-aws-ec2-metadata-token-ttl-seconds": "21600" },
    signal: AbortSignal.timeout(1000)
  });
  if (!tokenResponse.ok) throw new Error("IMDSv2 token request failed");

  const token = await tokenResponse.text();
  const response = await fetch(`${METADATA_BASE}/latest/meta-data/${path}`, {
    headers: { "X-aws-ec2-metadata-token": token },
    signal: AbortSignal.timeout(1000)
  });
  if (!response.ok) throw new Error(`IMDSv2 request failed for ${path}`);
  return (await response.text()).trim();
}

export async function getInstanceIdentity() {
  if (cached && Date.now() - cachedAt < cacheTtlMs) return cached;

  try {
    const [id, az, region, type] = await Promise.all([
      metadata("instance-id"),
      metadata("placement/availability-zone"),
      metadata("placement/region"),
      metadata("instance-type")
    ]);
    cached = { id, az, region, type, source: "imdsv2" };
  } catch {
    cached = { id: "local", az: "local", region: "local", type: "local", source: "unavailable" };
  }

  cachedAt = Date.now();
  return cached;
}

export function resetInstanceCache() {
  cached = null;
  cachedAt = 0;
}
