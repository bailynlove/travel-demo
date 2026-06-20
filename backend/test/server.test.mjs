import { test } from 'node:test';
import assert from 'node:assert/strict';
import { Readable } from 'node:stream';
import { createServer } from '../src/server.mjs';

test('POST /search uses configured provider and does not fall back to demo data without a key', async () => {
  const { server } = createServer({ searchEnv: {}, fetchSearch: async () => [] });
  const response = await request(server, {
    method: 'POST',
    url: '/search',
    body: { query: '杭州 西湖', destination: '杭州' }
  });

  assert.equal(response.status, 503);
  assert.equal(response.body.error, 'search_provider_not_configured');
  assert.equal(response.body.llmInference, false);
});

function request(server, { method, url, body }) {
  return new Promise((resolve) => {
    const payload = body === undefined ? undefined : JSON.stringify(body);
    const req = Readable.from(payload ? [Buffer.from(payload)] : []);
    req.method = method;
    req.url = url;
    const res = {
      status: 0,
      chunks: [],
      writeHead(status) {
        this.status = status;
      },
      end(chunk) {
        if (chunk) this.chunks.push(Buffer.from(chunk));
        resolve({
          status: this.status,
          body: JSON.parse(Buffer.concat(this.chunks).toString('utf8'))
        });
      }
    };
    server.emit('request', req, res);
  });
}
