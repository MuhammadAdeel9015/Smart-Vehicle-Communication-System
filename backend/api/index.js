const { createApp } = require('../src/app');
const app = createApp();

app.locals.ready.catch((error) => {
  console.error('Smart Vehicle API failed to initialize:', error.message);
});

module.exports = app;
