// Opt-in: exercise Claude Code's actual stream-json protocol, not a model's routing quality.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

function reply(res, model, id, skill) {
  res.writeHead(200, { 'Content-Type': 'text/event-stream' });
  const send = (type, fields = {}) => res.write(`event: ${type}\ndata: ${JSON.stringify({ type, ...fields })}\n\n`);
  send('message_start', { message: { id: `msg_${id}`, type: 'message', role: 'assistant', model,
    content: [], stop_reason: null, stop_sequence: null, usage: { input_tokens: 1, output_tokens: 0 } } });
  send('content_block_start', { index: 0, content_block: skill
    ? { type: 'tool_use', id: `toolu_${id}`, name: 'Skill', input: {} } : { type: 'text', text: '' } });
  send('content_block_delta', { index: 0, delta: skill
    ? { type: 'input_json_delta', partial_json: JSON.stringify({ skill }) }
    : { type: 'text_delta', text: 'PRIVATE response: task-router.' } });
  send('content_block_stop', { index: 0 });
  send('message_delta', { delta: { stop_reason: skill ? 'tool_use' : 'end_turn', stop_sequence: null }, usage: { output_tokens: 1 } });
  send('message_stop');
  res.end();
}

test('Claude Code: isolated Skill calls, empty sets, duplicate names and API failure', async t => {
  const home = mkdtempSync(join(tmpdir(), 'sdlc-trigger-host-'));
  t.after(() => rmSync(home, { recursive: true, force: true }));
  const path = join(home, 'observations.jsonl');
  const script = fileURLToPath(new URL('./skill-triggers.sh', import.meta.url));
  const cases = JSON.parse(readFileSync(new URL('../../plugins/sdlc/skills/task-router/agents/eval-set.json', import.meta.url), 'utf8'));
  const requests = cases.map(() => 0);
  const errors = new Set();
  let id = 0;
  const server = createServer(async (req, res) => {
    if (!req.url.startsWith('/v1/messages')) return res.writeHead(404).end();
    let raw = '';
    for await (const chunk of req) raw += chunk;
    const { model, tools = [], messages } = JSON.parse(raw);
    const texts = messages.flatMap(m => typeof m.content === 'string' ? [m.content] : m.content.map(b => b.text));
    const i = cases.findIndex(c => texts.includes(c.query));
    if (i < 0) return reply(res, model, ++id);
    if (!tools.find(tool => tool.name === 'Skill')?.input_schema?.properties?.skill) errors.add('missing Skill schema');
    if (tools.some(tool => ['Bash', 'Write', 'Edit', 'Read'].includes(tool.name))) errors.add('extra tools');
    if (raw.includes('should_trigger') || raw.includes(cases[i].note)) errors.add('label or rationale in request');
    const turn = requests[i]++;
    if (i === cases.length - 1) {
      res.writeHead(400, { 'Content-Type': 'application/json' });
      return res.end(JSON.stringify({ type: 'error', error: { type: 'invalid_request_error', message: 'PRIVATE fixture failure' } }));
    }
    const skill = cases[i].should_trigger && turn === 0 ? 'sdlc:task-router'
      : i === 0 && turn === 1 ? 'task-router' : null;
    reply(res, model, ++id, skill);
  });
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => server.close());
  const child = spawn(script, ['--model', 'sonnet', '--skill', 'task-router', '--timeout', '60', '--out', path], {
    cwd: home, stdio: ['ignore', 'pipe', 'pipe'], env: {
      PATH: process.env.PATH, HOME: home, CLAUDE_CONFIG_DIR: join(home, '.claude'), TMPDIR: home,
      ANTHROPIC_BASE_URL: `http://127.0.0.1:${server.address().port}`, ANTHROPIC_API_KEY: 'offline-fixture',
      HTTPS_PROXY: 'http://127.0.0.1:1', NO_PROXY: '127.0.0.1',
    },
  });
  let output = '';
  for (const stream of [child.stdout, child.stderr]) stream.on('data', chunk => { output += chunk; });
  const [code] = await once(child, 'close');
  assert.equal(code, 1, output);
  assert.deepEqual([...errors], []);
  assert.ok(requests.every(n => n > 0) && requests[0] >= 3, `${requests}: ${output}`);
  const raw = readFileSync(path, 'utf8');
  assert.ok(!cases.some(c => raw.includes(c.query) || raw.includes(c.note)));
  assert.doesNotMatch(raw + output, /PRIVATE/);
  const rows = raw.trim().split('\n').map(line => JSON.parse(line));
  assert.equal(rows.length, cases.length);
  for (const [i, row] of rows.entries()) {
    assert.equal(row.case, `task-router#${i}`);
    assert.equal(row.outcome, i === cases.length - 1 ? 'unscorable' : cases[i].should_trigger ? 'TP' : 'TN', output);
    if (i !== cases.length - 1) assert.deepEqual(row.observed, cases[i].should_trigger ? ['task-router'] : []);
  }
});
