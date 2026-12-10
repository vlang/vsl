import fs from 'node:fs';
import {
	buildAutoCloseComment,
	shouldAutoCloseMissingIssue,
} from './danger-core.mjs';

export async function runAutoClose({
	eventPayload,
	token,
	apiBase = 'https://api.github.com',
	fetchImpl = fetch,
}) {
	const eventAction = String(eventPayload?.action ?? '');
	const pr = eventPayload?.pull_request;
	const repoFullName = String(eventPayload?.repository?.full_name ?? '');

	if (!shouldAutoCloseMissingIssue({ eventAction, pr })) {
		return { closed: false, reason: 'not-applicable' };
	}

	if (!repoFullName || !pr?.number) {
		throw new Error('Missing repository full_name or pull_request.number in event payload');
	}
	if (!token) {
		throw new Error('Missing GITHUB_TOKEN for auto-close operation');
	}

	const headers = {
		Accept: 'application/vnd.github+json',
		Authorization: `Bearer ${token}`,
		'Content-Type': 'application/json',
		'X-GitHub-Api-Version': '2022-11-28',
	};

	const commentRes = await fetchImpl(
		`${apiBase}/repos/${repoFullName}/issues/${pr.number}/comments`,
		{
			method: 'POST',
			headers,
			body: JSON.stringify({ body: buildAutoCloseComment(repoFullName) }),
		}
	);
	if (!commentRes.ok) {
		throw new Error(`Failed to post auto-close comment: HTTP ${commentRes.status}`);
	}

	const closeRes = await fetchImpl(
		`${apiBase}/repos/${repoFullName}/pulls/${pr.number}`,
		{
			method: 'PATCH',
			headers,
			body: JSON.stringify({ state: 'closed' }),
		}
	);
	if (!closeRes.ok) {
		throw new Error(`Failed to close pull request #${pr.number}: HTTP ${closeRes.status}`);
	}

	return { closed: true, prNumber: pr.number };
}

if (import.meta.url === `file://${process.argv[1]}`) {
	const eventPath = process.env.GITHUB_EVENT_PATH;
	if (!eventPath) {
		throw new Error('GITHUB_EVENT_PATH is not set');
	}
	const eventPayload = JSON.parse(fs.readFileSync(eventPath, 'utf8'));
	const result = await runAutoClose({
		eventPayload,
		token: process.env.GITHUB_TOKEN ?? '',
	});
	console.log(JSON.stringify(result));
}
