const tokenPattern = /^(?:[0-9a-f]{2}){16,128}$/;
const groupPattern = /^[0-9a-f-]{36}$/;

export function wakeRequest(device, { endpoint, topic, bearer }) {
  if (!tokenPattern.test(device.token) || !groupPattern.test(device.group_id)) return null;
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
      "apns-push-type": "background",
      "apns-priority": "5",
      "apns-expiration": String(expiration),
      "apns-collapse-id": `kebab:${device.group_id}`
    },
    body: JSON.stringify({ aps: { "content-available": 1 }, "kebab.activity.group": device.group_id })
  });
}

export function buildDispatcher({ secret, config, claim, invalidate, send = fetch }) {
  return async function dispatch(request) {
    const headers = { "cache-control": "no-store" };
    if (request.method !== "POST") return new Response(null, { status: 405, headers });
    if (!secret || request.headers.get("authorization") !== `Bearer ${secret}`) {
      return new Response(null, { status: 401, headers });
    }
    try {
      const options = await config();
      if (!options) return new Response(null, { status: 503, headers });
      const devices = await claim();
      let accepted = 0;
      let rejected = 0;
      for (let index = 0; index < devices.length; index += 10) {
        await Promise.all(devices.slice(index, index + 10).map(async device => {
          const message = wakeRequest(device, options);
          if (!message) { rejected++; return; }
          try {
            const response = await send(message);
            if (response.ok) { accepted++; return; }
            if (response.status === 410) await invalidate(device.token, device.expires_at);
            rejected++;
          } catch {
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
