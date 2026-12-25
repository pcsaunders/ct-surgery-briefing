export const fail = (res, code, error) => res.status(code).json({ error });

// Logs the detail for the owner and shows visitors a plain message.
export const guard = (fn) => async (req, res) => {
  res.setHeader('Cache-Control', 'no-store');
  try { await fn(req, res); } catch (e) {
    console.error(e);
    fail(res, 500, 'Something went wrong. Try again in a minute.');
  }
};
export const isJsonPost = (req) => req.method === 'POST' && /^application\/json/.test(req.headers['content-type'] || '');
