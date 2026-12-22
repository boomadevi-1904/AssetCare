import { readFileSync } from 'node:fs';
const audit = JSON.parse(readFileSync(process.argv[2], 'utf8'));
if (!audit.metadata?.vulnerabilities || audit.error) throw new Error('Dependency audit did not return a usable result.');
// Explicit, narrowly scoped local-learning exceptions; new findings fail CI.
const accepted = { minio: 'high', 'query-string': 'high', 'decode-uri-component': 'high', 'stream-json': 'moderate' };
const advisoryIds = new Set(['GHSA-vcc3-ghjq-m6fr', 'GHSA-qr28-fpjm-wq7f', 'GHSA-528h-pc64-c93x', 'GHSA-hqr4-qq8f-hg3x', 'GHSA-mjw6-4jj6-33hc']);
const unexpected = Object.entries(audit.vulnerabilities ?? {}).filter(([name, value]) => accepted[name] !== value.severity || value.via.some((via) => typeof via === 'object' && !advisoryIds.has(via.url?.split('/').at(-1))));
console.log(JSON.stringify({ counts: audit.metadata.vulnerabilities, acceptedLocalOnly: Object.keys(accepted), unexpected: unexpected.map(([name, value]) => ({ name, severity: value.severity })) }));
if (unexpected.length) process.exitCode = 1;
