// CloudFront Function (viewer-request, cloudfront-js-2.0) on the /api/* behavior only.
// Removes the leading /api so API Gateway routes can be written as /users.
//   /api/users -> /users     /api/ -> /     /api -> /
function handler(event) {
  var request = event.request;
  var uri = request.uri;
  if (uri === '/api' || uri.indexOf('/api/') === 0) {
    uri = uri.substring(4);
    request.uri = uri === '' ? '/' : uri;
  }
  return request;
}
