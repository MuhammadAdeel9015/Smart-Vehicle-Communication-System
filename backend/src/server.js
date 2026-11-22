require('dotenv').config({ path: require('node:path').resolve(__dirname, '../.env') });

const port = Number(process.env.PORT || 3000);

async function start() {
  const { createApp } = require('./app');
  const app = createApp();
  await app.locals.ready;
  app.listen(port, () => {
    console.log(`Smart Vehicle API listening on port ${port}`);
  });
}

start().catch((error) => {
  console.error('Smart Vehicle API failed to initialize:', error.message);
  process.exitCode = 1;
});
