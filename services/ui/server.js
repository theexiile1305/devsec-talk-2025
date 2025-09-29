const express = require('express');
const path = require('path');
const app = express();
const PORT = process.env.PORT || 8080;

app.use('/static', express.static(path.join(__dirname, 'public')));

app.get('/', (req, res) => {
  res.sendFile(path.join(__dirname, 'public', 'index.html'));
});

// proxy-like helpers for demo convenience (ingress routes to these paths)
const http = require('http');

function forward(pathname, req, res) {
  const opts = {
    host: 'orders.app.svc.cluster.local',
    port: 8080,
    path: pathname,
    method: 'GET',
    headers: { 'Authorization': req.headers['authorization'] || '' }
  };
  const r = http.request(opts, (up) => {
    res.writeHead(up.statusCode, up.headers);
    up.pipe(res);
  });
  r.on('error', (e) => res.status(500).json({error: e.message}));
  r.end();
}

app.get('/orders', (req, res) => forward('/orders', req, res));
app.get('/call-payments', (req, res) => forward('/call-payments', req, res));
app.get('/payments', (req, res) => {
  const opts = { host: 'payments.app.svc.cluster.local', port: 8080, path: '/', method: 'GET' };
  const r = http.request(opts, (up) => { res.writeHead(up.statusCode, up.headers); up.pipe(res); });
  r.on('error', (e) => res.status(500).json({error: e.message}));
  r.end();
});

app.listen(PORT, () => console.log(`UI listening on ${PORT}`));
