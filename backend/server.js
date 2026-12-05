const http = require('http');
const {
  SatuSehatClient,
  handleSatuSehatHttp,
  loadEnvFile,
} = require('./satusehat_client');

loadEnvFile();

const PORT = parseInt(process.env.PORT || '3000', 10);
const HOST = process.env.HOST || '0.0.0.0';
const sharedClient = new SatuSehatClient();

const server = http.createServer(async (req, res) => {
  const urlPath = (req.url || '').split('?')[0];

  if (urlPath.startsWith('/api/satusehat/')) {
    const handled = await handleSatuSehatHttp(req, res, { client: sharedClient });
    if (handled) return;
  }

  if (req.method === 'GET' && urlPath === '/health') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ status: 'ok', service: 'obesight-backend' }));
    return;
  }

  if (res.headersSent || res.writableEnded) return;
  res.writeHead(404, { 'Content-Type': 'application/json' });
  res.end(JSON.stringify({ success: false, message: 'Endpoint tidak ditemukan.' }));
});

if (require.main === module) {
  server.on('error', (err) => {
    if (err && err.code === 'EADDRINUSE') {
      console.error(
        `[ObeSight Backend Error] Port ${PORT} sudah dipakai oleh proses lain (kemungkinan 'npm run dev' atau terminal backend lain masih aktif).`
      );
      console.error(
        `Solusi: hentikan proses/terminal lain yang memakai port ${PORT}, atau jika 'npm run dev' yang aktif maka endpoint /api/satusehat/* sudah ikut berjalan di port ${PORT}.`
      );
      process.exit(1);
    }
    console.error('[ObeSight Backend Error]', err?.message || err);
    process.exit(1);
  });

  server.listen(PORT, HOST, () => {
    console.log(`[ObeSight Backend] Server berjalan di http://${HOST}:${PORT}`);
    console.log(
      `[ObeSight SATUSEHAT] Status kredensial Sandbox: ${
        sharedClient.isConfigured() ? 'SIAP' : 'BELUM DIISI (.env)'
      }`
    );
  });
}

module.exports = { server };
