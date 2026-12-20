import assert from "node:assert/strict"
import { writeFile } from "node:fs/promises"
import { launch } from "chrome-launcher"
import { chromium } from "playwright-core"
import lighthouse from "lighthouse"
import profile from "./profile.json" with { type: "json" }

const base = process.argv[2]
assert.match(base, /^http:\/\/127\.0\.0\.1:\d+$/)
const url = base + "/register"
const chrome = await launch({ chromeFlags: ["--headless=new", "--disable-background-networking",
  "--no-proxy-server", "--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1"] })
try {
  const { lhr } = await lighthouse(url, {
    port: chrome.port, logLevel: "error", onlyCategories: ["performance", "accessibility"],
    formFactor: "mobile", throttlingMethod: "simulate",
    throttling: { rttMs: profile.latencyMs, throughputKbps: profile.downloadKbps, cpuSlowdownMultiplier: profile.cpuSlowdown }
  })
  assert(!lhr.runtimeError, lhr.runtimeError?.message)
  assert.equal(lhr.finalDisplayedUrl, url)
  const scores = {
    performance: Math.round(lhr.categories.performance.score * 100),
    accessibility: Math.round(lhr.categories.accessibility.score * 100),
    lcpMs: lhr.audits["largest-contentful-paint"].numericValue,
    cls: lhr.audits["cumulative-layout-shift"].numericValue,
    failedAudits: Object.entries(lhr.audits).filter(([, audit]) => audit.score === 0).map(([id]) => id)
  }
  const browser = await chromium.connectOverCDP("http://127.0.0.1:" + chrome.port)
  const context = await browser.newContext({ viewport: { width: 360, height: 740 }, isMobile: true, hasTouch: true })
  const page = await context.newPage()
  const session = await context.newCDPSession(page)
  await session.send("Emulation.setCPUThrottlingRate", { rate: profile.cpuSlowdown })
  await session.send("Network.enable")
  await session.send("Network.setCacheDisabled", { cacheDisabled: true })
  await session.send("Network.emulateNetworkConditions", { offline: false, latency: profile.latencyMs,
    downloadThroughput: profile.downloadKbps * 125, uploadThroughput: profile.uploadKbps * 125 })
  const errors = []
  page.on("pageerror", error => errors.push(error.name))
  const start = performance.now()
  assert.equal((await page.goto(url)).status(), 200)
  await page.getByRole("heading", { name: "Create your account" }).waitFor()
  assert(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), "Mobile horizontal overflow")
  scores.formReadyMs = Math.round(performance.now() - start)
  const fields = { name: "Synthetic Tester", organization_name: "Mobile sample", email: "perf@example.test",
    password: "synthetic mobile testing phrase", password_confirmation: "synthetic mobile testing phrase" }
  for (const [field, value] of Object.entries(fields)) await page.locator("#" + field).fill(value)
  for (const field of ["terms_accepted", "privacy_acknowledged"]) await page.locator("#" + field).check()
  await page.getByRole("button", { name: "Create account" }).click()
  await page.waitForURL(base + "/register/check-email")
  await page.getByRole("heading", { name: "Verification email sent" }).waitFor()
  scores.journeyMs = Math.round(performance.now() - start)
  await context.close()
  await browser.close()
  await writeFile("tmp/reports/performance/mobile.json", JSON.stringify(scores, null, 2))
  console.log("Mobile", scores)
  assert.deepEqual(errors, [])
  assert(scores.performance >= profile.minPerformance, "Lighthouse performance below budget")
  assert(scores.accessibility >= profile.minAccessibility, "Lighthouse accessibility below budget")
  assert(scores.journeyMs < profile.maxJourneyMs, "Signup journey above budget")
} finally {
  await chrome.kill()
}
