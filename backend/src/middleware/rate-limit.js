const { AppError } = require('../utils/errors');

function createRateLimiter({ windowMs, max }) {
  const attempts = new Map();
  let requestsSinceCleanup = 0;

  return (req, res, next) => {
    const now = Date.now();
    const key = req.ip || req.socket.remoteAddress || 'unknown';
    let bucket = attempts.get(key);
    if (!bucket || bucket.resetAt <= now) {
      bucket = { count: 0, resetAt: now + windowMs };
      attempts.set(key, bucket);
    }
    bucket.count += 1;
    res.set('RateLimit-Limit', String(max));
    res.set('RateLimit-Remaining', String(Math.max(0, max - bucket.count)));
    res.set('RateLimit-Reset', String(Math.ceil(bucket.resetAt / 1000)));
    requestsSinceCleanup += 1;
    if (requestsSinceCleanup >= 256) {
      requestsSinceCleanup = 0;
      for (const [ip, item] of attempts) {
        if (item.resetAt <= now) attempts.delete(ip);
      }
    }
    if (bucket.count > max) {
      return next(new AppError(429, 'RATE_LIMITED', 'Too many requests; try again later'));
    }
    return next();
  };
}

module.exports = { createRateLimiter };
