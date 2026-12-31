const tokenPattern = /^(?:[0-9a-f]{2}){16,128}$/;
const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function wakeRequest(device, { endpoint, topic, bearer }) {
  if (!tokenPattern.test(device.token) || !uuidPattern.test(device.group_id)) return null;
  const expiration = Math.floor(Date.parse(device.expires_at) / 1000);
  if (!Number.isFinite(expiration)) return null;
  return new Request(`${endpoint}/3/device/${device.token}`, {
    method: "POST",
    redirect: "error",
    signal: AbortSignal.timeout(6_000),
    headers: {
      authorization: `bearer ${bearer}`,
      "content-type": "application/json",
      "apns-topic": topic,
      "apns-id": crypto.randomUUID(),
      "apns-push-type": "background",
      "apns-priority": "5",
      "apns-expiration": String(expiration),
      "apns-collapse-id": `kebab:${device.group_id}`
    },
    body: JSON.stringify({ aps: { "content-available": 1 }, "kebab.activity.group": device.group_id })
  });
}

export function badgeWakeRequest(device, options) {
  if (!uuidPattern.test(device.badge_binding)) return null;
  const scan = Date.parse(device.scan_at);
  if (!Number.isFinite(scan)) return null;
  const wake = wakeRequest({
    token: device.token, group_id: device.badge_binding,
    expires_at: new Date(scan + 2 * 60 * 1000).toISOString()
  }, options);
  if (!wake) return null;
  wake.headers.set("apns-collapse-id", "kebab:activity-badge");
  return new Request(wake, {
    body: JSON.stringify({ aps: { "content-available": 1 }, "kebab.activity.badge": device.badge_binding })
  });
}

export function buildDispatcher({ secret, config, claim, invalidate, badgeClaim, badgeSignaled, send = fetch, trace = () => {} }) {
  return async function dispatch(request) {
    const headers = { "cache-control": "no-store" };
    if (request.method !== "POST") return new Response(null, { status: 405, headers });
    if (!secret || request.headers.get("authorization") !== `Bearer ${secret}`) {
      return new Response(null, { status: 401, headers });
    }
    try {
      const options = await config();
      if (!options) return new Response(null, { status: 503, headers });
      const badgeOnly = new URL(request.url).pathname.endsWith("/badge");
      const devices = await (badgeOnly ? badgeClaim() : claim());
      let accepted = 0;
      let rejected = 0;
      for (let index = 0; index < devices.length; index += 10) {
        await Promise.all(devices.slice(index, index + 10).map(async device => {
          const message = badgeOnly ? badgeWakeRequest(device, options) : wakeRequest(device, options);
          if (!message) { rejected++; return; }
          const started = Date.now();
          const requestID = message.headers.get("apns-id");
          const queuedAt = badgeOnly ? Date.parse(device.scan_at) : Date.parse(device.expires_at) - 300_000;
          const delivery = badgeOnly ? "badge" : "group";
          trace({ stage: "apns_request", at: new Date(started).toISOString(), delivery, requestID,
                  queuedMs: Math.max(0, started - queuedAt) });
          let response;
          try {
            response = await send(message);
            const providerID = response.headers.get("apns-id");
            trace({ stage: "apns_response", at: new Date().toISOString(), delivery, requestID,
                    providerID: uuidPattern.test(providerID ?? "") ? providerID : undefined,
                    elapsedMs: Date.now() - started, status: response.status });
            if (response.ok) {
              if (badgeOnly) await badgeSignaled(device);
              accepted++;
              return;
            }
            if (response.status === 410) {
              // A token can be replaced while the request is in flight.
              const report = await response.json().catch(() => ({}));
              const expiredAt = Number.isFinite(report?.timestamp) && report.timestamp > 0
                ? Math.min(queuedAt, report.timestamp) : queuedAt;
              await invalidate(device.token, new Date(expiredAt).toISOString());
            }
            rejected++;
          } catch {
            if (!response) trace({ stage: "apns_transport_error", at: new Date().toISOString(),
                                   delivery, requestID, elapsedMs: Date.now() - started });
            rejected++;
          }
        }));
      }
      return Response.json({ accepted, rejected }, { headers });
    } catch {
      return new Response(null, { status: 503, headers });
    }
  };
}
