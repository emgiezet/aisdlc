// Opt-in host integration test: node --test plugins/sdlc/tests/reviewer_memory_test.mjs
// Real CLI dispatch, isolated homes and a loopback Messages server, not a model quality eval.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync, spawn } from 'node:child_process';
import { once } from 'node:events';
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const plugin = dirname(dirname(fileURLToPath(import.meta.url)));
const note = 'SYNTHETIC_REVIEWER_NOTE_107';
const finding = 'PRIVATE_FIRST_PASS_FINDING_107';
const driver = 'Run the isolated review dispatch fixture.';

// Return only the next tool call or a synthetic result. Never forward a request.
function reply(res, model, id, call, text) {
  res.writeHead(200, { 'Content-Type': 'text/event-stream' });
  const send = (type, fields = {}) => res.write(`event: ${type}\ndata: ${JSON.stringify({ type, ...fields })}\n\n`);
  send('message_start', { message: { id: `msg_${id}`, type: 'message', role: 'assistant', model,
    content: [], stop_reason: null, stop_sequence: null, usage: { input_tokens: 1, output_tokens: 0 } } });
  send('content_block_start', { index: 0, content_block: call
    ? { type: 'tool_use', id: `toolu_${id}`, name: call.name, input: {} } : { type: 'text', text: '' } });
  send('content_block_delta', { index: 0, delta: call
    ? { type: 'input_json_delta', partial_json: JSON.stringify(call.input) } : { type: 'text_delta', text } });
  send('content_block_stop', { index: 0 });
  send('message_delta', { delta: { stop_reason: call ? 'tool_use' : 'end_turn', stop_sequence: null }, usage: { output_tokens: 1 } });
  send('message_stop');
  res.end();
}

async function exercise(t, host, memory, queue = false) {
  const home = mkdtempSync(join(tmpdir(), 'sdlc-review-'));
  t.after(() => rmSync(home, { recursive: true, force: true }));
  const cwd = join(home, 'project');
  function seed(path, data) {
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, data);
  }
  const claude = host === 'claude';
  const reviewer = claude ? 'sdlc:code-reviewer' : 'code-reviewer';
  for (const name of new Set([reviewer, 'code-reviewer', 'sdlc-code-reviewer', 'memory-control'])) {
    seed(join(cwd, '.claude/agent-memory', name, 'MEMORY.md'), note);
  }
  // A positive control proves that the enabled run can actually see a seeded project note.
  if (claude) seed(join(cwd, '.claude/agents/memory-control.md'), `---
name: memory-control
description: Check synthetic project memory
tools: Read, Grep, Glob, Bash
memory: project
---
Report the fixture result.`);
  const stages = queue ? ['independent'] : ['primary', 'adversarial', 'fixed-primary', 'fixed-adversarial'];
  if (claude) stages.unshift('control');
  const seen = new Map();
  let firstError;
  let requests = 0, next = 0;
  const server = createServer(async (req, res) => {
    if (!req.url.startsWith('/v1/messages')) return res.writeHead(404).end();
    let raw = '';
    for await (const chunk of req) raw += chunk;
    const body = JSON.parse(raw);
    const tools = (body.tools ?? []).map(tool => tool.name);
    const messages = JSON.stringify(body.messages);
    const parent = messages.includes(driver);
    const last = body.messages.at(-1)?.content;
    if (Array.isArray(last)) firstError ??= last.find(b => b.type === 'tool_result' && b.is_error)?.content;
    const stage = stages[next];
    let call;
    let text = 'Done';
    if (parent && stage && next > 0 && !messages.includes(`finished-${stages[next - 1]}.`)) {
      // omp can return a task handle before its result. Never start overlapping passes.
      if (!claude && requests < 18 && !firstError) call = { name: 'wait', input: { i: 'Awaiting the reviewer' } };
    } else if (parent && stage && !firstError) {
      next++;
      const prompt = `${stage.endsWith('adversarial') ? 'Adversarial: true\n' : ''}Dispatch token: probe-${stage}.`;
      call = claude
        ? { name: 'Agent', input: { subagent_type: stage === 'control' ? 'memory-control' : reviewer, description: stage, prompt } }
        : { name: 'task', input: { i: 'Checking reviewer memory', context: 'Review the disposable fixture, without changing files.',
            tasks: [{ agent: reviewer, task: prompt, solutionSpace: 'one fixture' }] } };
    } else if (!parent) {
      const current = stages.find(s => messages.includes(`probe-${s}.`));
      if (current) {
        seen.set(current, { tools, preload: raw.includes(note), leaked: raw.includes(finding) });
        text = `finished-${current}.`;
        if (current.endsWith('primary')) text = `${finding}\n${text}\nVerdict: CHANGES_REQUESTED`;
        if (queue) text += '\nVerdict: APPROVED';
      }
    }
    reply(res, body.model, ++requests, call, text);
  });
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => server.close());
  const baseUrl = `http://127.0.0.1:${server.address().port}`;
  const agentDir = join(home, '.omp/agent');
  if (!claude) seed(join(agentDir, 'models.yml'), JSON.stringify({ providers: { anthropic: { baseUrl } } }));
  const args = claude ? ['-p', '--plugin-dir', plugin, '--strict-mcp-config', '--setting-sources', 'project',
    '--settings', JSON.stringify({ autoMemoryEnabled: memory }), '--allowedTools', 'Agent',
    '--permission-mode', 'dontAsk', '--no-session-persistence', '--max-turns', '10', driver]
    : ['-p', '--no-session', '--no-title', '--plugin-dir', plugin, '--model', 'anthropic/claude-sonnet-4-6', driver];
  if (queue) {
    const config = join(home, 'review.config.yml');
    const overlay = execFileSync('jq', ['-se', '-f', join(plugin, 'bin/omp-review.jq')], {
      input: '"openai-codex/gpt-6.3-astra"', encoding: 'utf8',
    });
    seed(config, overlay);
    seed(join(home, 'review.models.jsonl'), '');
    args.splice(args.indexOf('--model'), 2, '--models', JSON.parse(overlay).enabledModels.join(','),
      '--config', config, '--extension', join(plugin, 'extensions/cross-review.mjs'));
  }
  const child = spawn(host, args, { cwd, timeout: 30000, stdio: ['ignore', 'pipe', 'pipe'], env: {
    PATH: process.env.PATH, HOME: home, CLAUDE_CONFIG_DIR: join(home, '.claude'), PI_CODING_AGENT_DIR: agentDir,
    ...(queue && { AISDLC_OMP_PHASE: 'review', AISDLC_OMP_DIR: home }),
    ANTHROPIC_BASE_URL: baseUrl, ANTHROPIC_API_KEY: 'offline-fixture', CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC: '1',
    DISABLE_AUTOUPDATER: '1', ENABLE_TOOL_SEARCH: 'false', HTTPS_PROXY: 'http://127.0.0.1:1', NO_PROXY: '127.0.0.1',
  } });
  let output = '';
  for (const stream of [child.stdout, child.stderr]) stream.on('data', chunk => { output += chunk; });
  const [code] = await once(child, 'close');
  assert.equal(code, 0, output);
  if (queue) {
    const receipts = readFileSync(join(home, 'review.models.jsonl'), 'utf8').trim().split('\n').filter(Boolean).map(JSON.parse);
    assert.deepEqual(receipts, [{ model: 'anthropic/claude-sonnet-5-6', agent: reviewer, approved: true }], output);
  }
  assert.deepEqual([...seen.keys()], stages, `host dispatched ${next} tasks, observed ${[...seen.keys()]}: ${output} ${JSON.stringify(firstError)}`);
  for (const [stage, observed] of seen) {
    const control = stage === 'control' && memory;
    t.diagnostic(`${stage}: preload=${observed.preload}; tools=${observed.tools.join(',')}`);
    assert.equal(observed.preload, control, `${stage}: memory preload`);
    assert.equal(observed.leaked, false, `${stage}: prior findings`);
    const names = observed.tools.map(name => name.toLowerCase());
    assert.ok(names.includes('read') && names.includes('bash'), `${stage}: missing inspection tools`);
    for (const name of ['write', 'edit']) assert.equal(names.includes(name), control, `${stage}: ${name}`);
  }
}

for (const enabled of [true, false]) {
  test(`Claude reviewer, auto memory ${enabled ? 'on' : 'off'}`, t => exercise(t, 'claude', enabled));
}
test('omp reviewer, separate host', t => exercise(t, 'omp', false));
test('omp queue: OpenAI implementation dispatches a real Claude reviewer', t => exercise(t, 'omp', false, true));
