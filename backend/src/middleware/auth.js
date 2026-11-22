const { forbidden, unauthorized } = require('../utils/errors');
const { asyncHandler } = require('../utils/async-handler');

function requireAuthentication(authService) {
  return asyncHandler(async (req, res, next) => {
    const authorization = req.get('authorization') || '';
    const match = /^Bearer ([^\s]+)$/.exec(authorization);
    if (!match) throw unauthorized();
    req.user = await authService.authenticate(match[1]);
    next();
  });
}

function requireRoles(...roles) {
  return (req, res, next) => {
    if (!req.user) return next(unauthorized());
    if (!roles.includes(req.user.role)) return next(forbidden());
    return next();
  };
}

module.exports = { requireAuthentication, requireRoles };
