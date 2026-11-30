// Unit tests for the CloudFront Functions. Run: node tests/functions/functions.test.js
// The function files are plain cloudfront-js code declaring `function handler(event)`.
const fs = require("fs");
const path = require("path");
const assert = require("assert");

function load(file) {
  const code = fs.readFileSync(path.join(__dirname, "..", "..", "modules", "cloudfront", "functions", file), "utf8");
  return new Function(code + "\nreturn handler;")();
}
const run = (handler, uri) => handler({ request: { uri, querystring: {} } }).uri;

let failed = 0;
function test(name, fn) {
  try { fn(); console.log("ok   " + name); } catch (e) { failed++; console.log("FAIL " + name + ": " + e.message); }
}

const spa = load("spa-rewrite.js");
test("spa: root becomes index.html", () => assert.strictEqual(run(spa, "/"), "/index.html"));
test("spa: client route becomes index.html", () => assert.strictEqual(run(spa, "/dashboard/settings"), "/index.html"));
test("spa: trailing slash route becomes index.html", () => assert.strictEqual(run(spa, "/dashboard/"), "/index.html"));
test("spa: asset with extension is untouched", () => assert.strictEqual(run(spa, "/assets/app.3f2a.js"), "/assets/app.3f2a.js"));
test("spa: favicon is untouched", () => assert.strictEqual(run(spa, "/favicon.ico"), "/favicon.ico"));
test("spa: index.html is untouched", () => assert.strictEqual(run(spa, "/index.html"), "/index.html"));
test("spa: dot in a parent directory does not count", () => assert.strictEqual(run(spa, "/v1.2/settings"), "/index.html"));
test("spa: keeps the querystring object", () => {
  const out = spa({ request: { uri: "/x", querystring: { a: { value: "1" } } } });
  assert.deepStrictEqual(out.querystring, { a: { value: "1" } });
});

const strip = load("strip-api.js");
test("strip: /api/users -> /users", () => assert.strictEqual(run(strip, "/api/users"), "/users"));
test("strip: nested path", () => assert.strictEqual(run(strip, "/api/a/b"), "/a/b"));
test("strip: /api/ -> /", () => assert.strictEqual(run(strip, "/api/"), "/"));
test("strip: /api -> /", () => assert.strictEqual(run(strip, "/api"), "/"));
test("strip: /apix/foo is untouched", () => assert.strictEqual(run(strip, "/apix/foo"), "/apix/foo"));
test("strip: /other is untouched", () => assert.strictEqual(run(strip, "/other"), "/other"));

console.log(failed === 0 ? "\nall passed" : "\n" + failed + " failed");
process.exit(failed === 0 ? 0 : 1);
