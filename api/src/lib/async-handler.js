// Express 4 does not forward rejected promises from async handlers to the
// error middleware; without this wrapper an unexpected DB error would become
// an unhandled rejection and crash the process.
export function wrapAsync(router) {
  for (const method of ['get', 'post', 'put', 'patch', 'delete']) {
    const original = router[method].bind(router);
    router[method] = (path, ...handlers) =>
      original(path, ...handlers.map((h) => (req, res, next) => Promise.resolve(h(req, res, next)).catch(next)));
  }
  return router;
}
