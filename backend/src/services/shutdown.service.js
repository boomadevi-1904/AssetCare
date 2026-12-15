export async function closeResources(server, disconnect, timeoutMs = 5000) {
  let timer;
  try {
    await Promise.race([
      (async () => {
        await new Promise((resolve, reject) => server.close((error) => error ? reject(error) : resolve()));
        await disconnect();
      })(),
      new Promise((_, reject) => { timer = setTimeout(() => reject(new Error('Shutdown timed out.')), timeoutMs); }),
    ]);
  } finally { clearTimeout(timer); }
}
