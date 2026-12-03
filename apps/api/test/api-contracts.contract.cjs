const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const root = path.resolve(__dirname, '../../..');
const read = (relativePath) => fs.readFileSync(path.join(root, relativePath), 'utf8');
const contract = JSON.parse(read('docs/api/api-contracts-v1.json'));

const apiAuth = read('apps/api/src/auth/auth.controller.ts');
const apiContent = read('apps/api/src/content/content.controller.ts');
const apiPublicContent = read('apps/api/src/content/public-content.controller.ts');
const mobileAuth = read('apps/mobile/lib/features/auth/data/winna_auth_service.dart');
const mobileFeed = read('apps/mobile/lib/features/feed/data/public_feed_service.dart');
const webHome = read('apps/web/src/components/home/winna-home.tsx');

assert.equal(contract.contractVersion, '1');
assert.equal(contract.basePath, '/api/v1');
assert.ok(apiAuth.includes("@Controller({ path: 'auth', version: '1' })"));

for (const endpoint of contract.auth.endpoints) {
  assert.ok(
    apiAuth.includes(`@${contract.auth.method === 'POST' ? 'Post' : 'Get'}('${endpoint.apiRoute}')`),
    `API is missing route ${endpoint.path}`,
  );
  assert.ok(mobileAuth.includes(`'${endpoint.mobilePath}'`), `Flutter client is missing ${endpoint.mobilePath}`);
  assert.ok(webHome.includes(`'${endpoint.webPath}'`), `Web client is missing ${endpoint.webPath}`);

  for (const field of endpoint.requiredRequestFields || []) {
    assert.ok(mobileAuth.includes(field), `Flutter auth request is missing field ${field}`);
    assert.ok(webHome.includes(field), `Web auth request is missing field ${field}`);
  }
  for (const field of endpoint.responseFields || []) {
    assert.ok(mobileAuth.includes(field), `Flutter auth response handling is missing field ${field}`);
    assert.ok(webHome.includes(field), `Web auth response handling is missing field ${field}`);
  }
}

assert.ok(apiPublicContent.includes("@Get('public/feed')"), 'API is missing the public feed route');
assert.ok(mobileFeed.includes(`'${contract.feed.public.mobilePath}'`), 'Flutter client is missing public feed route');
assert.ok(webHome.includes(contract.feed.public.webPath), 'Web client is missing public feed route');
assert.ok(apiContent.includes("@Get('feed')"), 'API is missing authenticated feed route');
assert.ok(mobileFeed.includes(`'${contract.feed.authenticated.mobilePath}'`), 'Flutter client is missing authenticated feed route');

for (const field of contract.feed.public.queryFields) {
  assert.ok(mobileFeed.includes(field), `Flutter feed client is missing query field ${field}`);
}
for (const field of contract.feed.public.webQueryFields) {
  assert.ok(webHome.includes(field), `Web feed client is missing query field ${field}`);
}
for (const field of contract.feed.public.response.required) {
  assert.ok(mobileFeed.includes(field), `Flutter feed parser is missing response field ${field}`);
  assert.ok(webHome.includes(field), `Web feed parser is missing response field ${field}`);
}

console.log(`PASS: API v${contract.contractVersion} auth and feed contracts match NestJS, Flutter (Android/iOS), and Web clients.`);
