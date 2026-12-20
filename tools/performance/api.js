import http from "k6/http"
import { check } from "k6"

const config = JSON.parse(open("./profile.json"))
const base = __ENV.BASE
if (!/^http:\/\/127\.0\.0\.1:\d+$/.test(base)) throw new Error("Local server required")

export const options = {
  vus: 2, iterations: config.iterations, maxRedirects: 0,
  thresholds: {
    checks: ["rate==1"],
    http_req_failed: ["rate==0"],
    http_req_duration: ["p(95)<" + config.maxApiMs]
  }
}

function probe(path) {
  const res = http.get(base + path, { timeout: "5s" })
  check(res, {
    [path]: r => r.status === 200 && r.headers["Content-Type"].includes("application/json") &&
      Object.keys(r.json()).length > 0 && r.timings.duration < config.maxApiMs
  })
}

export function setup() {
  config.paths.forEach(probe)
}

export default function () {
  probe(config.repeatPath)
}

export function handleSummary(data) {
  const metrics = data.metrics
  const duration = metrics.http_req_duration.values
  const result = { profile: __ENV.LABEL, requests: metrics.http_reqs.values.count,
    minimumMs: duration.min, medianMs: duration.med, p95Ms: duration["p(95)"],
    failed: Math.round(metrics.http_reqs.values.count * metrics.http_req_failed.values.rate),
    checksFailed: metrics.checks.values.fails }
  return { ["tmp/reports/performance/" + __ENV.LABEL + ".json"]: JSON.stringify(result, null, 2),
    stdout: JSON.stringify(result) + "\n" }
}
