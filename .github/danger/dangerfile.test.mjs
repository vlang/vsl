import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
	VSL_DANGER_CONFIG,
	detectNewTopLevelDirs,
	evaluatePr,
	hasLinkedIssue,
	stripHtmlComments,
} from './danger-core.mjs';

function runEval(prOverrides = {}, gitOverrides = {}) {
	const fails = [];
	const warnings = [];
	const messages = [];

	evaluatePr(
		{
			pr: {
				title: 'nn: improve validation (#734)',
				body: 'Closes #734\n\nValidated locally under systemd-run with VJOBS=1.',
				additions: 20,
				deletions: 5,
				...prOverrides,
			},
			git: {
				created_files: [],
				modified_files: ['ml/linreg.v', 'ml/linreg_test.v'],
				deleted_files: [],
				...gitOverrides,
			},
			config: VSL_DANGER_CONFIG,
		},
		{
			fail: (text) => fails.push(text),
			warn: (text) => warnings.push(text),
			message: (text) => messages.push(text),
		}
	);

	return { fails, warnings, messages };
}

test('strips HTML comments before evaluating body content', () => {
	const stripped = stripHtmlComments('<!-- Closes #123 -->\nCloses #');
	assert.equal(stripped.trim(), 'Closes #');
	assert.equal(hasLinkedIssue('docs: update readme', stripped), false);
});

test('fails when PR lacks an issue number or uses blank template', () => {
	const blankTemplateBody = `## Linked Issue
<!-- Required by Danger.js: link the discussed GitHub issue (e.g., Closes #123). -->
Closes #

## Summary
<!-- What does this PR change and why? -->
Added a helper function and verified tests locally.`;

	const resBlank = runEval({
		title: 'nn: add helper',
		body: blankTemplateBody,
	});
	assert.equal(resBlank.fails.length, 1);
	assert.match(resBlank.fails[0], /CONTRIBUTING\.md/);
	assert.match(resBlank.fails[0], /vlang-science\/projects\/1/);

	const resCommented = runEval({
		title: 'nn: add helper',
		body: '<!-- Closes #999 -->\nDetailed description of what changed and why.',
	});
	assert.equal(resCommented.fails.length, 1);
});

test('passes issue gate for keyword + reference forms', () => {
	for (const body of [
		'Closes #123\n\nImplemented helper and ran local tests.',
		'refs #456\n\nImplemented helper and ran local tests.',
		'Part of #12\n\nImplemented helper and ran local tests.',
		'Fixed: #9 and verified locally with the targeted tests.',
		'Resolves vlang-science/vsl#77 after discussion, tests pass locally.',
		'Closes https://github.com/vlang-science/vsl/issues/732 with local tests.',
		'Fixes other-org/other-repo#5 as discussed; verified locally.',
	]) {
		const res = runEval({ title: 'nn: add helper', body });
		assert.equal(res.fails.length, 0, `unexpected fail for ${body}`);
	}
});

test('fails for bare issue numbers, title-only PR numbers and commented keywords', () => {
	for (const [title, body] of [
		['nn: add helper', 'See #123 for context. Implemented helper and ran tests.'],
		['nn: add helper', 'Implemented helper (#123) and ran local tests cleanly.'],
		['nn: add helper (#789)', 'Implemented helper and ran local tests cleanly.'],
		['Closes #789', 'Implemented helper and ran local tests cleanly.'],
		['nn: add helper', 'Bare URL https://github.com/vlang-science/vsl/issues/732 only.'],
		['nn: add helper', '<!-- Closes #999 -->\nImplemented helper and ran tests.'],
		['nn: add helper', 'Closes #\n\nImplemented helper and ran local tests.'],
		['nn: add helper', 'Disclosed #123 is unrelated; implemented helper and tests.'],
	]) {
		const res = runEval({ title, body });
		assert.equal(res.fails.length, 1, `expected fail for ${title} / ${body}`);
		assert.match(res.fails[0], /Closes #123/);
		assert.match(res.fails[0], /CONTRIBUTING\.md/);
	}
});

test('warns on new top-level directories or new submodule v.mod files', () => {
	const resNewDir = runEval(
		{},
		{
			created_files: ['experimental_foo/bar.v'],
			modified_files: ['experimental_foo/bar_test.v'],
		}
	);
	assert.equal(resNewDir.warnings.length, 1);
	assert.match(resNewDir.warnings[0], /`experimental_foo`/);

	const resSubmodule = runEval(
		{},
		{
			created_files: ['ml/new_sub/v.mod', 'ml/new_sub/mod_test.v'],
			modified_files: [],
		}
	);
	assert.equal(resSubmodule.warnings.length, 1);
	assert.match(resSubmodule.warnings[0], /ml\/new_sub\/v\.mod/);
});

test('does not warn on existing top-level directories', () => {
	const detected = detectNewTopLevelDirs(
		['ml/new_estimator.v', 'blas/new_test.v', 'signal/new_filter.v', 'ndimage/new_op.v', '.github/workflows/ci.yml'],
		VSL_DANGER_CONFIG.knownTopLevelDirs
	);
	assert.deepEqual(detected.newTopLevelDirs, []);
	assert.deepEqual(detected.newSubmodules, []);

	const res = runEval(
		{},
		{
			created_files: ['ml/new_estimator.v', 'ml/new_estimator_test.v'],
			modified_files: [],
		}
	);
	assert.equal(res.warnings.length, 0);
});

test('warns when PR description is missing or shorter than 30 chars after comment stripping', () => {
	const res = runEval({
		body: '<!-- comment -->\nCloses #734',
	});
	assert.equal(res.fails.length, 0);
	assert.ok(res.warnings.some((w) => w.includes('short description')));
});

test('warns on oversized PRs by lines or file count', () => {
	const resLines = runEval({ additions: 700, deletions: 150 });
	assert.ok(resLines.warnings.some((w) => w.includes('850 lines changed')));

	const manyFiles = Array.from({ length: 21 }, (_, idx) => `la/f_${idx}_test.v`);
	const resFiles = runEval({}, { created_files: manyFiles, modified_files: [] });
	assert.ok(resFiles.warnings.some((w) => w.includes('21 files')));
});

test('warns when non-test .v files change without *_test.v and skips warning for docs/examples', () => {
	const resMissingTest = runEval(
		{},
		{
			created_files: [],
			modified_files: ['la/blas.v'],
		}
	);
	assert.ok(resMissingTest.warnings.some((w) => w.includes('*_test.v')));
	assert.ok(resMissingTest.messages.some((m) => m.includes('audit_public_docs.py --summary')));

	const resDocsOnly = runEval(
		{},
		{
			created_files: [],
			modified_files: ['docs/ARCHITECTURE.md'],
		}
	);
	assert.equal(resDocsOnly.warnings.length, 0);
	assert.equal(resDocsOnly.messages.length, 0);

	const resExamplesOnly = runEval(
		{},
		{
			created_files: [],
			modified_files: ['examples/ode_demo/main.v'],
		}
	);
	assert.equal(resExamplesOnly.warnings.length, 0);
	assert.equal(resExamplesOnly.messages.length, 0);
});

test('dangerfile.js stays fork-safe without child_process or PR head file reads', () => {
	const here = path.dirname(fileURLToPath(import.meta.url));
	const dangerfilePath = path.resolve(here, '../../dangerfile.js');
	const src = fs.readFileSync(dangerfilePath, 'utf8');
	assert.doesNotMatch(src, /child_process/);
	assert.doesNotMatch(src, /execSync|spawnSync|execFile/);
	assert.doesNotMatch(src, /readFileSync/);
});

import {
	buildAutoCloseComment,
	isExemptBot,
	shouldAutoCloseMissingIssue,
} from './danger-core.mjs';
import { runAutoClose } from './auto-close-unlinked-pr.mjs';

test('exempts dependabot and other bots from issue-link gate and auto-close', () => {
	const depPr = {
		title: 'chore(deps): bump actions/checkout from 4 to 7',
		body: 'Bumps actions/checkout.',
		user: { login: 'dependabot[bot]', type: 'Bot' },
	};
	assert.equal(isExemptBot(depPr), true);
	assert.equal(shouldAutoCloseMissingIssue({ eventAction: 'opened', pr: depPr }), false);
	const res = runEval(depPr);
	assert.equal(res.fails.length, 0);

	const humanPr = {
		title: 'feat: add helper',
		body: 'Added a helper without linking an issue.',
		user: { login: 'contributor', type: 'User' },
	};
	assert.equal(isExemptBot(humanPr), false);
	assert.equal(shouldAutoCloseMissingIssue({ eventAction: 'opened', pr: humanPr }), true);
	// Must never auto-close existing PRs on synchronize/edited/reopened
	assert.equal(shouldAutoCloseMissingIssue({ eventAction: 'synchronize', pr: humanPr }), false);
	assert.equal(shouldAutoCloseMissingIssue({ eventAction: 'edited', pr: humanPr }), false);
	assert.equal(shouldAutoCloseMissingIssue({ eventAction: 'reopened', pr: humanPr }), false);
});

test('runAutoClose posts explanatory comment and closes newly opened unlinked PR', async () => {
	const calls = [];
	const mockFetch = async (url, init) => {
		calls.push({ url, method: init.method, body: JSON.parse(init.body) });
		return { ok: true, status: 200 };
	};
	const result = await runAutoClose({
		eventPayload: {
			action: 'opened',
			repository: { full_name: 'vlang-science/vsl' },
			pull_request: {
				number: 999,
				state: 'open',
				title: 'feat: unlinked change',
				body: 'No issue linked here.',
				user: { login: 'someone', type: 'User' },
			},
		},
		token: 'test-token',
		fetchImpl: mockFetch,
	});
	assert.deepEqual(result, { closed: true, prNumber: 999 });
	assert.equal(calls.length, 2);
	assert.equal(calls[0].method, 'POST');
	assert.match(calls[0].url, /\/issues\/999\/comments$/);
	assert.match(calls[0].body.body, /Closes #123/);
	assert.equal(calls[1].method, 'PATCH');
	assert.match(calls[1].url, /\/pulls\/999$/);
	assert.deepEqual(calls[1].body, { state: 'closed' });
	assert.match(buildAutoCloseComment('vlang-science/vsl'), /CONTRIBUTING\.md/);
});
