import { createServer, request } from "node:http";
let offline = false;
createServer((req, res) => {
  const path = new URL(req.url, "http://127.0.0.1").pathname;
  if (path === "/__test/network/down" || path === "/__test/network/up") {
    offline = path.endsWith("down");
    res.setHeader("Cache-Control", "no-store");
    res.end("OK");
    return;
  }
  if (offline && req.url.startsWith("/rest/")) {
    req.socket.destroy();
    return;
  }
  const upstream = request({ hostname: "127.0.0.1", port: 55540, method: req.method, path: req.url, headers: req.headers }, (response) => {
    res.writeHead(response.statusCode, response.headers);
    response.pipe(res);
  });
  upstream.on("error", () => { res.writeHead(502); res.end(); });
  req.pipe(upstream);
}).listen(55551, "127.0.0.1");
