const currentYear = new Date().getFullYear();

const isString = (min, max, pattern) => (value) => (
  typeof value === 'string'
  && value.trim().length >= min
  && value.trim().length <= max
  && (!pattern || pattern.test(value.trim()))
);

const isInteger = (min, max) => (value) => (
  Number.isInteger(value) && value >= min && value <= max
);

const isEmail = (value) => (
  typeof value === 'string'
  && value.length <= 254
  && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value.trim())
);

const schemas = {
  register: {
    name: { required: true, validate: isString(2, 80) },
    email: { required: true, validate: isEmail },
    password: { required: true, validate: isString(10, 128) },
    role: { required: true, validate: (value) => ['owner', 'public'].includes(value) },
    phone: {
      validate: (value) => value === null
        || value === ''
        || isString(7, 30, /^\+?[0-9][0-9 ()-]{5,28}$/)(value),
    },
  },
  login: {
    email: { required: true, validate: isEmail },
    password: { required: true, validate: isString(1, 128) },
  },
  profile: {
    name: { validate: isString(2, 80) },
    email: { validate: isEmail },
    phone: { validate: isString(7, 30, /^\+?[0-9][0-9 ()-]{5,28}$/) },
  },
  vehicle: {
    make: { required: true, validate: isString(1, 60) },
    model: { required: true, validate: isString(1, 60) },
    year: { required: true, validate: isInteger(1900, currentYear + 1) },
    color: { required: true, validate: isString(1, 40) },
    plate: { required: true, validate: isString(3, 20, /^[A-Za-z0-9 -]+$/) },
  },
  vehiclePatch: {
    make: { validate: isString(1, 60) },
    model: { validate: isString(1, 60) },
    year: { validate: isInteger(1900, currentYear + 1) },
    color: { validate: isString(1, 40) },
    plate: { validate: isString(3, 20, /^[A-Za-z0-9 -]+$/) },
  },
  qrValidate: {
    token: { required: true, validate: isString(20, 2048) },
  },
  message: {
    vehicleToken: { required: true, validate: isString(20, 2048) },
    category: {
      required: true,
      validate: (value) => ['parking', 'safety', 'lights', 'damage', 'other'].includes(value),
    },
    content: { required: true, validate: isString(8, 500) },
  },
  messageReply: {
    content: { required: true, validate: isString(8, 500) },
  },
  complaint: {
    vehicleToken: { required: true, validate: isString(20, 2048) },
    category: {
      required: true,
      validate: (value) => ['parking', 'safety', 'lights', 'damage', 'other'].includes(value),
    },
    content: { required: true, validate: isString(8, 1000) },
  },
  complaintStatus: {
    status: {
      required: true,
      validate: (value) => ['pending', 'reviewed', 'resolved', 'rejected'].includes(value),
    },
  },
};

module.exports = { schemas };
