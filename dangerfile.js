'use strict';

const path = require('node:path');
const { pathToFileURL } = require('node:url');

schedule(async () => {
	const corePath = path.resolve(__dirname, '.github/danger/danger-core.mjs');
	const { evaluatePr, VSL_DANGER_CONFIG } = await import(pathToFileURL(corePath).href);

	evaluatePr(
		{
			pr: danger.github.pr,
			git: danger.git,
			config: VSL_DANGER_CONFIG,
		},
		{ fail, warn, message }
	);
});
