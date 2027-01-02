// Loaded explicitly by the queue, including in omp's child sessions. Never read project config.
import { appendFileSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

const reviewers = new Set(['reviewer', 'code-reviewer', 'security-reviewer', 'security-review', 'auditor']);
const writers = new Set(['write', 'edit', 'ast_edit', 'bash', 'eval']);

export default function crossReview(pi, env = process.env) {
  const { AISDLC_OMP_DIR: dir, AISDLC_OMP_PHASE: phase } = env;
  if (!dir || !['implement', 'review'].includes(phase)) return;
  const path = join(dir, `${phase}.models.jsonl`);
  const record = entry => appendFileSync(path, `${JSON.stringify(entry)}\n`);
  if (phase === 'implement') {
    const seen = new Set();
    pi.on('assistant_message', ({ message }) => {
      // Record the model that issued the call, before a fallback can change ctx.model.
      // Shell and eval can change files even on a non-zero exit.
      if (!message.content.some(b => b.type === 'toolCall' && writers.has(b.name))) return;
      const model = `${message.provider}/${message.model}`;
      if (!seen.has(model)) {
        record(model);
        seen.add(model);
      }
    });
    return;
  }

  const models = JSON.parse(readFileSync(join(dir, 'review.config.yml'), 'utf8')).enabledModels;
  // Route the whole review, including custom agents using @auditor and security passes.
  pi.on('before_subagent_spawn', () => ({ model: models }));
  pi.on('before_agent_start', (event, ctx) => {
    if (ctx.agent.kind === 'main') {
      return { systemPrompt: `${event.systemPrompt}\nQueue review: dispatch code-reviewer. Never autofix, even on your own PR. Without a completed independent approval, do not post APPROVED or add merge-ready. Report NEEDS HUMAN if the reviewer is unavailable.` };
    }
  });
  pi.on('before_provider_request', (_, ctx) => {
    if (!models.includes(`${ctx.model?.provider}/${ctx.model?.id}`)) {
      record({ agent: ctx.agent.name, model: ctx.model?.id, approved: false });
      ctx.abort();
    }
  });
  pi.on('assistant_message', ({ message }, ctx) => {
    const model = `${message.provider}/${message.model}`;
    const agent = ctx.agent.name.split(':').at(-1);
    if (!models.includes(model)) {
      record({ agent, model, approved: false });
      ctx.abort();
    } else if (ctx.agent.kind === 'sub' && reviewers.has(agent) && message.stopReason === 'stop') {
      const text = message.content.filter(b => b.type === 'text').map(b => b.text).join('').trim();
      const approved = /(?:^|\n)Verdict: APPROVED$/.test(text) && !/NEEDS HUMAN|Verdict: CHANGES_REQUESTED/.test(text);
      record({ agent, model, approved });
    }
  });
  pi.on('tool_call_final', ({ input }) => {
    // Match additions in the GitHub and local descriptors, never removal on a blocked PR.
    const command = input.command ?? input.code ?? '';
    if (!/--approve\b|(?:--add-label\s+|labels\[\]=|\.labels\s*\+\s*\[)["']?merge-ready/.test(command)) return;
    const receipts = readFileSync(path, 'utf8').trim().split('\n').filter(Boolean).map(JSON.parse);
    if (!receipts.length || receipts.some(r => !r.approved || !models.includes(r.model))) {
      return { block: true, reason: 'No independent reviewer approval. Do not mark the PR merge-ready.' };
    }
  });
}
