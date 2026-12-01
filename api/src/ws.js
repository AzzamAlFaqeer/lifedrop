import { WebSocketServer } from 'ws';
import { verifyAccessToken } from './lib/tokens.js';

// WebSocket channel used for live chat delivery. Clients send messages over
// REST (single write path) and receive pushed message events here.
export function attachWebSocket(server, { db, config, sockets }) {
  const wss = new WebSocketServer({ noServer: true });

  server.on('upgrade', (req, socket, head) => {
    if (!req.url?.startsWith('/ws')) {
      socket.destroy();
      return;
    }
    const url = new URL(req.url, 'http://localhost');
    const userId = verifyAccessToken(config, url.searchParams.get('token') || '');
    if (!userId) {
      socket.write('HTTP/1.1 401 Unauthorized\r\n\r\n');
      socket.destroy();
      return;
    }
    wss.handleUpgrade(req, socket, head, (ws) => {
      ws.userId = userId;
      wss.emit('connection', ws, req);
    });
  });

  wss.on('connection', (ws) => {
    if (!sockets.has(ws.userId)) sockets.set(ws.userId, new Set());
    sockets.get(ws.userId).add(ws);
    ws.on('close', () => {
      const set = sockets.get(ws.userId);
      if (set) {
        set.delete(ws);
        if (!set.size) sockets.delete(ws.userId);
      }
    });
  });
  return wss;
}
