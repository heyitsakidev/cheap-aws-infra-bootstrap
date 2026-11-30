// CloudFront Function (viewer-request, cloudfront-js-2.0) on the DEFAULT behavior.
// Single-page-app routing: a path whose last segment has no file extension is a client-side
// route, so serve /index.html and let the SPA router handle it. Paths with an extension
// (/assets/app.js, /favicon.ico) are real files and are left alone, so a missing file still
// returns S3's own error instead of being disguised as the app.
// It runs only on the default (SPA) behavior, never on /api/*.
//
// Customize here: for example, exempt a prefix, or rewrite to `uri + '/index.html'` for
// multi-page static exports. See README "Customizing SPA routing".
function handler(event) {
  var request = event.request;
  var uri = request.uri;
  var lastSlash = uri.lastIndexOf('/');
  if (uri.indexOf('.', lastSlash) === -1) {
    request.uri = '/index.html';
  }
  return request;
}
