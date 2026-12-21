// Opt-in: node --test plugins/sdlc/tests/merge_buddy_dispatch_test.mjs
// Real installed command, CLI and descriptor reads; loopback synthetic controller, zero model calls.
// This proves host transport, not model attention, instruction following or merge-gate judgement.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawn, spawnSync } from 'node:child_process';
import { once } from 'node:events';
import { mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const plugin = dirname(dirname(fileURLToPath(import.meta.url)));
const selector = join(plugin, 'bin/scribe-dispatch');
const descriptor = readFileSync(join(plugin, 'templates/trackers/local.md'), 'utf8');
const childToken = 'merge-buddy-collector-108';
const privateComment = 'PRIVATE_TRACKER_COMMENT_108';
const title = 'Read-only local queue fixture 108';

function seed(path, data) {
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(path, data);
}

// Snapshot the entire project, including newly created paths, not just seeded tracker files.
function snapshot(root) {
  return readdirSync(root, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name)).map(entry => {
    const path = join(root, entry.name);
    return [entry.name, entry.isDirectory() ? snapshot(path) : readFileSync(path, 'utf8')];
  });
}

for (const [label, config, expected, code] of [
  ['missing config', undefined, 'inline', 0],
  ['absent key', '{}', 'inline', 0],
  ['unrelated key', '{"model":"sonnet"}', 'inline', 0],
  ['empty roles', '{"model_roles":{}}', 'sdlc-scribe', 0],
  ['configured roles', '{"model_roles":{"smol":"haiku"}}', 'sdlc-scribe', 0],
  ['null still means key present', '{"model_roles":null}', 'sdlc-scribe', 0],
  ['false still means key present', '{"model_roles":false}', 'sdlc-scribe', 0],
  ['malformed JSON', '{', '', 2],
  ['array is not config', '[]', '', 2],
  ['empty file', '', '', 2],
  ['multiple objects', '{}\n{}', '', 2],
]) {
  test(`GH-108 selector: ${label}, no writes`, t => {
    const cwd = mkdtempSync(join(tmpdir(), 'sdlc-dispatch-'));
    t.after(() => rmSync(cwd, { recursive: true, force: true }));
    if (config !== undefined) seed(join(cwd, '.aisdlc/config.json'), config);
    const before = snapshot(cwd);
    const result = spawnSync(selector, [], { cwd, encoding: 'utf8' });
    assert.ifError(result.error);
    assert.equal(result.status, code, result.stderr);
    assert.equal(result.stdout.trim(), expected);
    if (code !== 0) assert.match(result.stderr, /scribe-dispatch: cannot read config object/);
    assert.deepEqual(snapshot(cwd), before);
  });
}

// Only the read operations required by collection may be executed. Use the shipped local
// descriptor, including check-merge once available (#114), rather than a tracker stub.
function operation(name, values = {}) {
  assert.ok(['list-prs', 'get-pr', 'check-merge', 'get-pr-checks'].includes(name));
  const section = descriptor.split(`### ${name}\n`)[1]?.split('\n### ')[0];
  assert.ok(section, `missing local operation ${name}`);
  const body = section.match(/^`([^`]+)`/m)?.[1];
  assert.ok(body, `missing shell body for ${name}`);
  return 'P=.aisdlc/tracker/prs.jsonl; ' + body.replace(/\{(state|label|n|entry)\}/g, (_, key) => {
    assert.ok(Object.hasOwn(values, key), `missing parameter ${key}`);
    return values[key];
  });
}

function text(content) {
  return typeof content === 'string' ? content : (content ?? []).map(block => block.text ?? '').join('\n');
}

// No proxy or remote API: respond only with the next deterministic tool call or fixture result.
function reply(res, model, id, call, result) {
  res.writeHead(200, { 'Content-Type': 'text/event-stream' });
  const send = (type, fields = {}) => res.write(`event: ${type}\ndata: ${JSON.stringify({ type, ...fields })}\n\n`);
  send('message_start', { message: { id: `msg_${id}`, type: 'message', role: 'assistant', model,
    content: [], stop_reason: null, stop_sequence: null, usage: { input_tokens: 1, output_tokens: 0 } } });
  send('content_block_start', { index: 0, content_block: call
    ? { type: 'tool_use', id: `toolu_${id}`, name: call.name, input: {} } : { type: 'text', text: '' } });
  send('content_block_delta', { index: 0, delta: call
    ? { type: 'input_json_delta', partial_json: JSON.stringify(call.input) } : { type: 'text_delta', text: result } });
  send('content_block_stop', { index: 0 });
  send('message_delta', { delta: { stop_reason: call ? 'tool_use' : 'end_turn', stop_sequence: null }, usage: { output_tokens: 1 } });
  send('message_stop');
  res.end();
}

async function exercise(t, roles) {
  const home = mkdtempSync(join(tmpdir(), 'sdlc-merge-buddy-'));
  t.after(() => rmSync(home, { recursive: true, force: true }));
  const cwd = join(home, 'project');
  // Keep Git objects outside the snapshot. The guarded tracker resolves local branch refs.
  function git(args) {
    const run = spawnSync('git', args, { cwd: home, encoding: 'utf8' });
    assert.equal(run.status, 0, run.stderr);
    return run.stdout.trim();
  }
  git(['clone', '--quiet', '--shared', '--no-checkout', '--separate-git-dir', join(home, 'objects'),
    git(['-C', plugin, 'rev-parse', '--show-toplevel']), cwd]);
  const head = git(['-C', cwd, 'rev-parse', 'HEAD']);
  for (const branch of ['fixture-base', 'fixture-review']) git(['-C', cwd, 'branch', branch, head]);
  seed(join(cwd, '.claude/sdlc.md'), 'Tracker descriptor: .claude/trackers/local.md\nPR label: ai-sdlc\n');
  seed(join(cwd, '.claude/trackers/local.md'), descriptor);
  seed(join(cwd, '.aisdlc/config.json'), JSON.stringify(roles ? { model_roles: { smol: 'haiku' } } : {}));
  seed(join(cwd, '.aisdlc/tracker/prs.jsonl'), JSON.stringify({ number: 41, title,
    branch: 'fixture-review', baseRefName: 'fixture-base', labels: ['ai-sdlc', 'merge-ready'], state: 'open', isDraft: false,
    url: 'local#41', body_path: 'specs/FIXTURE/pr-body.md', reviews: [], verdict: 'PASS' }) + '\n');
  seed(join(cwd, '.aisdlc/tracker/prs/41.comments.md'),
    `2026-01-01T00:00:00Z @qa\n# QA report — FIXTURE\nVerdict: PASS\n${privateComment}\n`);
  seed(join(cwd, '.aisdlc/tracker/checks/41.json'), '[{"name":"fixture-check-108","state":"SUCCESS"}]');
  seed(join(cwd, 'specs/FIXTURE/pr-body.md'), 'PRIVATE_PR_BODY_108');
  const before = snapshot(cwd);
  const guarded = descriptor.includes('\n### check-merge\n');
  const detail = guarded ? 'check-merge' : 'get-pr';
  const reads = [
    ['profile', { name: 'Read', input: { file_path: join(cwd, '.claude/sdlc.md') } }],
    ['descriptor', { name: 'Read', input: { file_path: join(cwd, '.claude/trackers/local.md') } }],
    ['list-prs', { name: 'Bash', input: { command: operation('list-prs', { state: 'open', label: 'ai-sdlc' }) } }],
    [detail, { name: 'Bash', input: { command: operation(detail, { n: '41', entry: 'merge-buddy' }) } }],
  ];
  if (!guarded) reads.push(['get-pr-checks', { name: 'Bash', input: { command: operation('get-pr-checks', { n: '41' }) } }]);
  let requests = 0, selected, sentSelector = false, dispatched = false, firstError;
  const steps = { parent: 0, collector: 0 };
  const pending = new Map(), results = new Map(), calls = [];
  const server = createServer(async (req, res) => {
    if (!req.url.startsWith('/v1/messages')) return res.writeHead(404).end();
    try {
      let raw = '';
      for await (const chunk of req) raw += chunk;
      const body = JSON.parse(raw);
      const actor = text(body.messages.find(message => message.role === 'user')?.content).includes(childToken)
        ? 'collector' : 'parent';
      // Only a child's initial user prompt contains the dispatch token.
      // Hosts may append reminders after a tool result. Inspect the returned history,
      // not merely its last message, and require every requested read's actual result.
      for (const message of body.messages) {
        for (const block of Array.isArray(message.content) ? message.content : []) {
          if (block.type !== 'tool_result') continue;
          assert.ok(!block.is_error, text(block.content));
          const key = pending.get(block.tool_use_id);
          if (key) results.set(key, text(block.content));
        }
      }
      if (actor === 'parent' && results.has('selector') && !selected) {
        selected = results.get('selector').trim();
        assert.ok(['inline', 'sdlc-scribe'].includes(selected), selected);
      }
      let call, key, result = 'Synthetic transport complete; no merge decision evaluated.';
      if (actor === 'parent' && !sentSelector) {
        sentSelector = true;
        key = 'selector';
        call = { name: 'Bash', input: { command: `"${selector}"` } };
      } else if (actor === 'parent' && selected === 'sdlc-scribe' && !dispatched) {
        dispatched = true;
        key = 'dispatch';
        // Explicitly block for the compact result; newer hosts otherwise launch async.
        call = { name: 'Agent', input: { subagent_type: 'sdlc:sdlc-scribe', description: 'Collect local queue facts', run_in_background: false,
          prompt: `${childToken}. Read .claude/sdlc.md and its descriptor. Collect list-prs open ai-sdlc, ${guarded ? 'check-merge 41 merge-buddy' : 'get-pr 41, get-pr-checks 41'}. Return compact facts only. No mutations or gate decisions.` } };
      } else if (actor === 'collector' || (actor === 'parent' && selected === 'inline')) {
        const step = reads[steps[actor]++];
        if (step) [key, call] = step;
        else if (guarded) result = JSON.stringify({ number: 41, title, pipeline: 'merge-ready', via: JSON.parse(results.get(detail)).via });
        else result = JSON.stringify({ number: 41, title, pipeline: 'merge-ready', mergeable: 'MERGEABLE',
          checks: [{ name: 'fixture-check-108', state: 'SUCCESS' }], verdict: 'PASS' });
      }
      if (call) {
        assert.ok((body.tools ?? []).some(tool => tool.name === call.name), `${actor}: ${call.name} unavailable`);
        calls.push([actor, key]);
        pending.set(`toolu_${requests + 1}`, key);
      }
      reply(res, body.model, ++requests, call, result);
    } catch (error) {
      firstError ??= error;
      res.writeHead(400).end(JSON.stringify({ error: { type: 'invalid_request_error', message: error.message } }));
    }
  });
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => server.close());
  const child = spawn('claude', ['-p', '--plugin-dir', plugin, '--model', 'sonnet', '--strict-mcp-config',
    '--setting-sources', 'project', '--settings', '{"autoMemoryEnabled":false}', '--allowedTools', 'Read,Bash,Agent',
    '--permission-mode', 'dontAsk', '--no-session-persistence', '--max-turns', '12', '/sdlc:merge-buddy'],
  { cwd, timeout: 30000, stdio: ['ignore', 'pipe', 'pipe'], env: {
    PATH: process.env.PATH, HOME: home, CLAUDE_CONFIG_DIR: join(home, '.claude'), CLAUDE_PLUGIN_ROOT: plugin,
    ANTHROPIC_BASE_URL: `http://127.0.0.1:${server.address().port}`, ANTHROPIC_API_KEY: 'offline-fixture',
    CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC: '1', DISABLE_AUTOUPDATER: '1', ENABLE_TOOL_SEARCH: 'false',
    HTTPS_PROXY: 'http://127.0.0.1:1', HTTP_PROXY: 'http://127.0.0.1:1', NO_PROXY: '127.0.0.1',
  } });
  let output = '';
  for (const stream of [child.stdout, child.stderr]) stream.on('data', chunk => { output += chunk; });
  const [code] = await once(child, 'close');
  assert.ifError(firstError);
  assert.equal(code, 0, output);
  assert.equal(selected, roles ? 'sdlc-scribe' : 'inline');
  assert.equal(dispatched, roles);
  const actor = roles ? 'collector' : 'parent';
  assert.deepEqual(calls, [['parent', 'selector'], ...(roles ? [['parent', 'dispatch']] : []),
    ...reads.map(([key]) => [actor, key])], output);
  for (const [key] of reads) assert.ok(results.has(key), `missing actual ${key} result; returned: ${[...results.keys()]}`);
  assert.match(results.get('profile'), /\.claude\/trackers\/local\.md/);
  assert.match(results.get('descriptor'), /Tracker provider: local/);
  assert.match(results.get('list-prs'), new RegExp(title));
  if (guarded) {
    const gate = JSON.parse(results.get(detail));
    assert.equal(gate.pr, 41);
    assert.equal(gate.via, 'merge-buddy');
    assert.equal(gate.head, head);
    assert.equal(gate.base, 'fixture-base');
    assert.ok(!results.get(detail).includes(privateComment));
  } else {
    assert.match(results.get(detail), new RegExp(privateComment));
    assert.match(results.get(detail), /MERGEABLE/);
    assert.match(results.get('get-pr-checks'), /fixture-check-108/);
  }
  if (roles) {
    assert.match(results.get('dispatch'), guarded ? /merge-buddy/ : /fixture-check-108/);
    assert.ok(!results.get('dispatch').includes(privateComment), 'raw comments leaked from collector result');
    assert.ok(!results.get('dispatch').includes('PRIVATE_PR_BODY_108'), 'raw PR body leaked from collector result');
  }
  assert.deepEqual(snapshot(cwd), before, 'project or local tracker mutated');
  t.diagnostic(`${selected}: real ${reads.map(([key]) => key).join('/')}; project unchanged`);
}

for (const roles of [false, true]) {
  test(`GH-108 installed merge-buddy: model_roles ${roles ? 'present delegates' : 'absent reads inline'}`, t => exercise(t, roles));
}
