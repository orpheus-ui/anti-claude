const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
const source = fs.readFileSync(path.join(__dirname, '../../BrowserExtension/background.js'), 'utf8');

function harness() {
  const event = () => ({ addListener(fn) { this.listener = fn; } });
  const state = { status: { allowed: false, reason: 'blocked', protocolVersion: 1 }, rules: [], stored: {}, tabs: [], changes: [], fail: false };
  const api = {
    runtime: { id: 'local-test', getURL: name => 'chrome-extension://local-test/' + name,
      sendNativeMessage: async () => { if (state.fail) throw Error('missing host'); return state.status; },
      onInstalled: event(), onStartup: event(), onMessage: event() },
    declarativeNetRequest: {
      getSessionRules: async () => state.rules,
      updateSessionRules: async ({ removeRuleIds, addRules = [] }) => {
        state.rules = state.rules.filter(rule => !removeRuleIds.includes(rule.id)).concat(addRules);
      }
    },
    storage: { session: {
      set: async value => Object.assign(state.stored, value),
      get: async key => ({ [key]: state.stored[key] }),
      remove: async key => { delete state.stored[key]; }
    } },
    tabs: { query: async () => state.tabs, get: async id => ({ id, url: api.runtime.getURL('blocked.html') }),
      create: async () => {}, update: async (id, value) => state.changes.push({ id, ...value }), onRemoved: event() },
    action: { onClicked: event() },
    alarms: { create() {}, onAlarm: event() },
    webNavigation: { onBeforeNavigate: event(), onErrorOccurred: event() }
  };
  const context = vm.createContext({ chrome: api, URL, console });
  vm.runInContext(source, context);
  const sender = { id: api.runtime.id, url: api.runtime.getURL('blocked.html'), tab: { id: 3 } };
  const message = (command, from = sender) => new Promise(resolve => api.runtime.onMessage.listener({ command }, from, resolve));
  return { state, api, context, message, sender };
}

test('native host missing or bad protocol never produces an allow', async () => {
  const h = harness();
  h.state.fail = true;
  assert.equal((await h.message('status')).allowed, false);
  h.state.fail = false;
  h.state.status = { allowed: true, protocolVersion: 99 };
  assert.equal((await h.message('status')).allowed, false);
});

test('retry requires live readiness and installs only a per-tab main-frame allow', async () => {
  const h = harness();
  h.state.stored['3'] = 'https://claude.ai/chat/123';
  await h.message('retry');
  assert.equal(h.state.rules.length, 0);
  h.state.status = { allowed: true, reason: 'ready', protocolVersion: 1 };
  await h.message('retry');
  assert.equal(h.state.rules.length, 1);
  assert.equal(h.state.rules[0].condition.tabIds[0], 3);
  assert.deepEqual(Array.from(h.state.rules[0].condition.resourceTypes), ['main_frame']);
  assert.equal(h.state.changes[0].url, 'https://claude.ai/chat/123');
});

test('a tampered destination cannot become an open redirect', async () => {
  const h = harness();
  h.state.status = { allowed: true, protocolVersion: 1 };
  for (const target of ['javascript:alert(1)', 'https://claude.ai.evil.test/', 'https://evil.test/?claude.ai']) {
    h.state.stored['3'] = target;
    await h.message('retry');
  }
  assert.equal(h.state.changes.length, 0);
});

test('webpages cannot request session allow rules', () => {
  const h = harness();
  const accepted = h.api.runtime.onMessage.listener({ command: 'retry' }, { id: 'local-test', url: 'https://claude.ai/', tab: { id: 3 } }, () => {});
  assert.equal(accepted, false);
});

test('VPN loss removes all temporary allows and replaces open Claude pages', async () => {
  const h = harness();
  h.state.rules = [{ id: 10003 }];
  h.state.tabs = [{ id: 3, url: 'https://claude.ai/chat/123' }, { id: 4, url: 'https://example.com/' }];
  await vm.runInContext('refresh()', h.context);
  assert.equal(h.state.rules.length, 0);
  assert.equal(h.state.changes.length, 1);
  assert.equal(h.state.changes[0].url, 'chrome-extension://local-test/blocked.html');
  assert.equal(h.state.stored['3'], 'https://claude.ai/chat/123');
});

test('domain matching uses hostname boundaries and only HTTP schemes', () => {
  const h = harness();
  for (const url of ['https://claude.ai/', 'https://a.claude.com/', 'http://api.anthropic.com/']) {
    assert.equal(vm.runInContext(`isClaudeURL(${JSON.stringify(url)})`, h.context), true);
  }
  for (const url of ['file://claude.ai/', 'https://notclaude.ai/', 'https://claude.ai.evil.test/']) {
    assert.equal(vm.runInContext(`isClaudeURL(${JSON.stringify(url)})`, h.context), false);
  }
});

test('navigation failure shows the warning even when providers report ready', async () => {
  const h = harness();
  h.state.status = { allowed: true, protocolVersion: 1 };
  h.state.rules = [{ id: 10003 }];
  h.api.webNavigation.onErrorOccurred.listener({ frameId: 0, tabId: 3, url: 'https://claude.ai/', error: 'net::ERR_NETWORK_ACCESS_DENIED' });
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(h.state.rules.length, 0);
  assert.equal(h.state.changes[0].url, 'chrome-extension://local-test/blocked.html#connection-error');
});
