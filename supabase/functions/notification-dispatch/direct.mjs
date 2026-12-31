import { badgeWakeRequest, wakeRequest } from "./handler.mjs";

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const invalidTokenReasons = new Set(["BadDeviceToken", "DeviceTokenNotForTopic", "Unregistered"]);

export function directAlertRequest(device, options) {
  if (!uuid.test(device.request_id)) return null;
  const request = wakeRequest({ ...device, group_id: device.route_id }, options);
  if (!request) return null;
  request.headers.set("apns-id", device.request_id);
  request.headers.set("apns-push-type", "alert");
  request.headers.set("apns-priority", "10");
  return new Request(request, {
    body: JSON.stringify({
      aps: { alert: { title: "New activity in Kebab" }, sound: "default" },
      "kebab.activity.route": device.route_id,
    }),
  });
}

function providerRetry(status, reason, after) {
  if (status >= 500 && status <= 599) return 900;
  if (status === 429 && reason === "TooManyRequests") {
    return /^\d{1,4}$/.test(after ?? "") ? Math.max(15, Number(after)) : 30;
  }
  return null;
}

function providerReason(value) {
  // APNs defines these diagnostic codes as simple names, never pass the
  // response through as arbitrary text or log a request URL.
  return typeof value === "string" && /^[A-Za-z][A-Za-z0-9]{1,60}$/.test(value) ? value : undefined;
}

async function sendDelivery({ device, options, send, finish, invalidate, trace }) {
  const message = directAlertRequest(device, options);
  if (!message) {
    await finish(device, "closed");
    return;
  }
  const started = Date.now();
  const context = {
    eventID: device.event_id,
    eventKind: device.event_kind,
    accountRef: device.account_ref,
    installationID: device.device_id,
    requestID: device.request_id,
    enqueuedAt: device.enqueued_at,
  };
  trace({ stage: "alert_request", at: new Date(started).toISOString(), ...context });
  let response;
  try {
    response = await send(message);
  } catch {
    trace({ stage: "alert_transport_unknown", at: new Date().toISOString(), ...context });
    // APNs may have accepted it. Keep the opaque route resolvable, but
    // never resend when we lack a definitive provider rejection.
    return;
  }

  const report = response.ok ? null : await response.json().catch(() => null);
  const reason = providerReason(report?.reason);
  const providerID = response.headers.get("apns-id");
  trace({
    stage: "alert_response", at: new Date().toISOString(), ...context,
    providerID: uuid.test(providerID ?? "") ? providerID : undefined,
    status: response.status, reason,
  });

  if (response.ok) {
    await finish(device, "accepted");
    if (device.badge_binding) {
      const wake = badgeWakeRequest({ ...device, scan_at: new Date().toISOString() }, options);
      if (wake) {
        try {
          const wakeResponse = await send(wake);
          trace({ stage: "alert_badge_wake", at: new Date().toISOString(), ...context,
                  wakeRequestID: wake.headers.get("apns-id"), status: wakeResponse.status });
        } catch {
          trace({ stage: "alert_badge_wake_unknown", at: new Date().toISOString(), ...context });
        }
      }
    }
    return;
  }

  const retryAfter = providerRetry(response.status, reason, response.headers.get("retry-after"));
  await finish(device, retryAfter === null ? "closed" : "retry", retryAfter ?? 0);
  if (response.status === 410 || invalidTokenReasons.has(reason)) {
    // A newer login can refresh the same token while this alert is queued.
    // A rejection for the older job must not retire its new registration.
    const queuedAt = Date.parse(device.enqueued_at);
    if (Number.isFinite(queuedAt)) {
      const cutoff = Number.isFinite(report?.timestamp) && report.timestamp > 0
        ? Math.min(queuedAt, report.timestamp) : queuedAt;
      await invalidate(device.token, new Date(cutoff).toISOString());
    }
  }
}

export function buildDirectDispatcher({
  secret, config, dueAt, pending, claim, finish, invalidate, defer,
  send = fetch, trace = () => {}, wait = ms => new Promise(resolve => setTimeout(resolve, ms)),
}) {
  async function runJobs(jobs, options) {
    for (let offset = 0; offset < jobs.length; offset += 5) {
      const batch = jobs.slice(offset, offset + 5);
      await Promise.all(batch.map(async job => {
        const devices = await claim(job);
        await Promise.all(devices.map(device => sendDelivery({
          device, options, send, finish, invalidate, trace,
        })));
      }));
    }
  }
  function background(task) {
    defer(task.catch(() => trace({ stage: "alert_worker_error", at: new Date().toISOString() })));
    return new Response(null, { status: 202, headers: { "cache-control": "no-store" } });
  }
  return async request => {
    if (request.method !== "POST") return new Response(null, { status: 405 });
    const recovery = new URL(request.url).pathname.endsWith("/direct-recovery");
    if (recovery) {
      if (!secret || request.headers.get("authorization") !== `Bearer ${secret}`) {
        return new Response(null, { status: 401 });
      }
      const options = await config();
      if (!options) return new Response(null, { status: 503 });
      return background((async () => runJobs((await pending()).map(row => row.job_id), options))());
    }

    const body = await request.json().catch(() => null);
    if (typeof body?.job !== "string" || !uuid.test(body.job)) return new Response(null, { status: 400 });
    const due = await dueAt(body.job);
    if (!due) return new Response(null, { status: 204 });
    const waitMs = Date.parse(due) - Date.now();
    if (!Number.isFinite(waitMs) || waitMs > 50_000) return new Response(null, { status: 400 });
    const options = await config();
    if (!options) return new Response(null, { status: 503 });
    return background((async () => {
      // Respect the approved group window. Slight clock skew must not
      // preempt the DB check, which owns the actual due timestamp.
      if (waitMs >= 0) await wait(waitMs + 250);
      await runJobs([body.job], options);
    })());
  };
}
