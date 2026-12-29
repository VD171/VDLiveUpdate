#!/usr/bin/env node
/*
 * ======================================================================
 *  VDLiveUpdate (VDLU)  ::  flashless, incremental module updates
 *  A self-update engine for KernelSU/APatch/Magisk modules.
 *
 *  Copyright (C) 2026  VD171
 *  SPDX-License-Identifier: Apache-2.0
 *
 *  Site           : https://vd171.ru
 *  Site           : https://vd.priv8.ru
 *  Site           : https://vd171.github.io/VD-Modules/
 *  Source         : https://github.com/VD171/VDLiveUpdate
 *  GitHub         : @VD171 https://github.com/VD171
 *  XDA-Developers : @VD171 https://xdaforums.com/m/vd171.4699873/
 *  Telegram       : @VD_Priv8 https://t.me/VD_Priv8
 *  Channel        : @Priv8_VD https://t.me/Priv8_VD
 *  Discord        : @VD.Priv8 https://discord.com/users/1296831918989639721
 *  E-mail         : vd.priv8@pm.me
 * ======================================================================
 */
/*
 * Flow test for webui/vdlu.js: drives the widget against a fake root shell that honours the engine contract
 * (journal.json, config, lock.d, cancel, check.json), with no dependency beyond node.
 * It covers the async paths a syntax check or an injection audit cannot see: retry over an old journal,
 * a failure before any plan exists, concurrent config writes, and a runtime language switch.
 *
 * Known-bad check: the same cases must FAIL on a widget from before the fixes, or they prove nothing.
 *
 * Usage: node tools/webui-flow-test.js [path/to/vdlu.js]     exit 0 = all pass, 1 = a case failed
 * SPDX-License-Identifier: Apache-2.0
 */
'use strict';
const fs = require('fs'), path = require('path'), vm = require('vm'), os = require('os'), cp = require('child_process');
const FILE = process.argv[2] || path.join(__dirname, '..', 'webui', 'vdlu.js');
const SRC = fs.readFileSync(FILE, 'utf8');
const D = '/d', sleep = (ms) => new Promise((r) => setTimeout(r, ms));

class El {
  constructor(tag) { this.tag = tag; this.kids = {}; this.list = []; this._a = {}; this._l = {}; this._c = new Set(); this.style = {}; this.hidden = false; this.textContent = ''; this.value = ''; this._h = ''; this.options = []; const c = this._c;
    this.classList = { add: (...x) => x.forEach((k) => c.add(k)), remove: (...x) => x.forEach((k) => c.delete(k)), contains: (k) => c.has(k), toggle: (k, f) => { const on = f === undefined ? !c.has(k) : !!f; on ? c.add(k) : c.delete(k); return on; } }; }
  set innerHTML(v) { this._h = v; this.kids = {}; this.list = []; this.multi = null; } get innerHTML() { return this._h; } get children() { return this.list; }
  get className() { return [...this._c].join(' '); } set className(v) { this._c.clear(); String(v).split(/\s+/).filter(Boolean).forEach((k) => this._c.add(k)); }
  setAttribute(k, v) { this._a[k] = String(v); } getAttribute(k) { return k in this._a ? this._a[k] : null; }
  addEventListener(t, f) { (this._l[t] = this._l[t] || []).push(f); } fire(t, e) { (this._l[t] || []).forEach((f) => f(e || { preventDefault() {} })); }
  appendChild(n) { n.parentNode = this; this.list.push(n); return n; } insertBefore(n) { return this.appendChild(n); }
  // every configurable field is parsed out of the markup, so a selector returns the same node on each call
  fields() { if (!this.multi) { this.multi = []; const re = /<(span|input|select)\b[^>]*data-cfg="([^"]+)"[^>]*>/g; let m; while ((m = re.exec(this._h))) { const e = new El(m[1]); e._a['data-cfg'] = m[2]; const cl = /class="([^"]*)"/.exec(m[0]); if (cl) e.className = cl[1]; const mn = /min="(\d+)"/.exec(m[0]); if (mn) e._a.min = mn[1]; const df = /data-def="(\d+)"/.exec(m[0]); if (df) e._a['data-def'] = df[1]; this.multi.push(e); } } return this.multi; }
  querySelectorAll(s) { const f = this.fields(); if (s.startsWith('.vdlu-sw')) return f.filter((e) => e._c.has('vdlu-sw')); if (s.startsWith('.vdlu-num')) return f.filter((e) => e._c.has('vdlu-num')); if (s.startsWith('.vdlu-fld') && s.includes(':not')) return f.filter((e) => !e._c.has('vdlu-sw') && !e._c.has('vdlu-num')); if (s.startsWith('.vdlu-fld')) return f.filter((e) => !e._c.has('vdlu-sw')); return []; }
  querySelector(s) { let m = /data-cfg="?([\w-]+)/.exec(s); if (m) return this.fields().find((e) => e._a['data-cfg'] === m[1]) || null; m = /\[data-(\w)="?(\w+)"?\]/.exec(s); if (!m) return null; const k = m[1] + m[2]; if (!this.kids[k]) { if (!this._h.includes('data-' + m[1] + '="' + m[2] + '"')) return null; this.kids[k] = new El('x'); if (new RegExp('data-' + m[1] + '="' + m[2] + '"[^>]*hidden').test(this._h)) this.kids[k].hidden = true; } return this.kids[k]; }
}

function world(opt) {
  opt = opt || {};
  const fsx = { config: 'source=file:///feed\nprofile=hardened\nauto_on_reboot=0\nsilent_update=0\n' }, st = { launches: [], execs: 0, lock: false, pidAlive: true, failRead: false, onLaunch: null, checkOut: '{"update":false,"from":5,"to":5}', delay: 1 };
  const exec = async (cmd) => {
    st.execs++; await sleep(st.delay);
    if (st.loseNext) { st.loseNext = false; return new Promise(() => {}); }   // the bridge never answers
    let m;
    if (/ENGINE_VERSION/.test(cmd)) return (st.engine || '') + '\n';
    if (/^getprop /.test(cmd)) return (opt.abi || '') + '\n';
    if (/update\.sh' (run|resume) /.test(cmd)) { const w = /update\.sh' (run|resume) /.exec(cmd)[1]; st.launches.push(w); const old = 'journal' in fsx ? fsx.journal : '__VDLU_ABSENT__\n'; if (/^rm -f '[^']*\/cancel'/.test(cmd)) delete fsx.cancel; if (st.onLaunch) st.onLaunch(w, st.launches.length); if (st.loseLaunch) return new Promise(() => {}); return old; }
    if (/update\.sh' check /.test(cmd)) { st.checks = (st.checks || 0) + 1; delete fsx['check.json']; if (st.onCheck) { st.onCheck(); return 'started'; } setTimeout(() => { fsx['check.json'] = st.checkOut; }, 5); return 'started'; }
    if (/lock\.d/.test(cmd)) { st.lastLock = cmd; if (st.onLock) st.onLock(); const usesPid = /kill -0/.test(cmd); return (st.lock && (!usesPid || st.pidAlive)) ? 'R\n' : 'G\n'; }
    if (/journal\.json/.test(cmd)) return 'journal' in fsx ? fsx.journal : '__VDLU_ABSENT__\n';
    if (/^umask 022; touch .*cancel/.test(cmd)) { fsx.cancel = ''; return ''; }
    if (/^rm -f .*cancel/.test(cmd)) { delete fsx.cancel; return ''; }
    if (/\/cancel'/.test(cmd)) return 'cancel' in fsx ? 'P\n' : 'G\n';
    if (/check\.json/.test(cmd)) { if (/^rm/.test(cmd)) { delete fsx['check.json']; return ''; } if (!('check.json' in fsx)) throw new Error('rc=1'); return fsx['check.json']; }
    if ((m = /<< 'VDLUEOF'\n([\s\S]*?)VDLUEOF/.exec(cmd))) { await sleep(5); st.lastWrite = cmd; fsx.config = m[1]; return ''; }
    if (/\/config'/.test(cmd)) { if (st.failRead) throw new Error('bridge'); return ('config' in fsx ? fsx.config + '\n' : '') + '__VDLU_END__\n'; }
    return '';
  };
  const body = new El('body'), states = [];
  const win = { localStorage: { _m: {}, getItem(k) { return k in this._m ? this._m[k] : null; }, setItem(k, v) { this._m[k] = String(v); } } };
  const ctx = vm.createContext({ window: win, document: { body, getElementById: () => null, createElement: (t) => new El(t), addEventListener() {} }, setTimeout, clearTimeout, setInterval, clearInterval, Promise, console, Uint8Array, fetch: opt.fetch, AbortController, btoa: (s) => Buffer.from(s, 'binary').toString('base64') });
  vm.runInContext(SRC, ctx, { filename: 'vdlu.js' });
  const V = win.VDLU;
  V.init({ exec, vdluDir: D, moduleDir: '/m', modid: 'x', module: 'X', pollMs: 10, toast() {}, i18n: opt.i18n, onState: (j, o) => states.push(o) });
  const toast = () => body.list.find((e) => e.id === 'vdlu-toast');
  return { V, fsx, st, body, states, toast, line: () => { const t = toast(); return t && !t.hidden ? t.querySelector('[data-r=ln]').innerHTML : null; } };
}
const J = (o) => JSON.stringify(Object.assign({ target: 7, from: 5, phase: 'fetch', state: 'FETCHING', total: 4, done: 1, current: 'a', bytes: 1, cancelled: false, error: null, updated: 't0' }, o));
async function until(fn, ms) { const t = Date.now(); while (Date.now() - t < (ms || 1500)) { if (fn()) return true; await sleep(5); } return false; }

const cases = {
  'retry over an old ERROR journal follows the new run': async () => {
    const w = world(); w.fsx.journal = J({ state: 'ERROR', error: 'old failure' });
    w.st.onLaunch = () => { w.st.lock = true; setTimeout(() => { w.fsx.journal = J({ updated: 't1', done: 2 }); }, 60); setTimeout(() => { w.fsx.journal = J({ state: 'PENDING_REBOOT', updated: 't2', done: 4 }); w.st.lock = false; }, 140); };
    await w.V.startUpdate(); await sleep(40);
    if (/old failure/.test(w.line() || '')) return 'showed the previous error while the new run was working';
    return await until(() => /needs a reboot/.test(w.line() || '')) || 'never reached the reboot verdict, line=' + w.line();
  },
  'resume over a cancelled journal follows the new run': async () => {
    const w = world(); w.fsx.journal = J({ cancelled: true });
    w.st.onLaunch = () => { w.st.lock = true; setTimeout(() => { w.fsx.journal = J({ state: 'PENDING_REBOOT', updated: 't2' }); w.st.lock = false; }, 80); };
    await w.V.resume(); await sleep(40);
    if (/Cancelled/.test(w.line() || '')) return 'reported Cancelled while resuming';
    return await until(() => /needs a reboot/.test(w.line() || '')) || 'stuck, line=' + w.line();
  },
  'a run that fails with the SAME journal still ends with a verdict': async () => {
    const w = world(); w.fsx.journal = J({ state: 'ERROR', error: 'same' });
    await w.V.startUpdate();
    return await until(() => /same/.test(w.line() || '')) || 'no verdict, line=' + w.line();
  },
  'offline before a plan exists is reported, not hidden': async () => {
    const w = world(); w.st.checkOut = '{"ok":false,"error":"offline"}';
    w.st.onLaunch = () => { w.fsx.journal = J({ target: 0, phase: 'diff', state: 'DIFFING', total: 0, done: 0, current: '' }); };
    await w.V.startUpdate();
    return await until(() => /Offline/.test(w.line() || '')) || 'user saw: ' + w.line();
  },
  'an up-to-date run says so and never claims an applied version': async () => {
    const w = world();
    w.st.onLaunch = () => { w.st.lock = true; w.fsx.journal = J({ target: 0, phase: 'diff', state: 'DIFFING', total: 0, done: 0, current: '' }); setTimeout(() => { delete w.fsx.journal; w.st.lock = false; }, 40); };
    await w.V.startUpdate();
    if (!await until(() => /Up to date/.test(w.line() || ''))) return 'user saw: ' + w.line();
    return !w.states.some((o) => typeof (o || {}).line === 'function' && /verified/.test(o.line())) || 'claimed verified';
  },
  'an update asked for during a check waits for the lock of the check': async () => {
    const w = world(); w.fsx.journal = J({ state: 'ERROR', error: 'offline' });
    w.st.onCheck = () => { w.st.lock = true; setTimeout(() => { w.st.lock = false; w.fsx['check.json'] = w.st.checkOut; }, 120); };
    w.st.onLaunch = () => { if (w.st.lock) return; w.fsx.journal = J({ state: 'DONE', phase: 'done', updated: 't9' }); };   // busy: the run leaves with the journal untouched
    w.V.check(); await sleep(20); await w.V.startUpdate();
    return await until(() => /verified/.test(w.line() || ''), 3000) || 'user saw: ' + w.line();
  },
  'a verdict that lands between the last read and the lock is the one shown': async () => {
    const w = world(); w.st.onLaunch = () => { w.st.lock = true; w.fsx.journal = J({ updated: 't1', state: 'DIFFING', phase: 'diff', total: 0, done: 0 }); };
    w.st.onLock = () => { if (w.st.launches.length && w.st.lock) { w.st.lock = false; w.fsx.journal = J({ state: 'DONE', phase: 'done', updated: 't2' }); } };
    await w.V.startUpdate(); await until(() => /verified|Up to date|Error/.test(w.line() || ''), 3000);
    return /verified/.test(w.line() || '') || 'user saw: ' + w.line();
  },
  'the panel says when the engine is older than the screen, and only then': async () => {
    const own = +/var ENGINE = (\d+)/.exec(SRC)[1], seen = []; for (const v of [own - 1, own, own + 1, ''].map(String)) { const w = world(), p = new El('div'); w.st.engine = v; await w.V.mountUpdatesPanel(p); await sleep(20); seen.push(p.querySelector('[data-a=old]').textContent ? 1 : 0); }
    return seen.join('') === '1000' || 'shown for: ' + seen.join('');
  },
  'a .zip waiting for the reboot says so in the user\'s language': async () => {
    const w = world({ i18n: { deferredZip: 'reinicie primeiro' } }); w.st.onLaunch = () => { w.fsx.journal = J({ state: 'DEFERRED', phase: 'apply', current: 'zip waiting for the reboot', updated: 't1' }); };
    await w.V.startUpdate(); return await until(() => /reinicie primeiro/.test(w.line() || '')) || 'user saw: ' + w.line();
  },
  'an engine killed with its lock left behind is surfaced': async () => {
    const w = world(); w.st.onLaunch = () => { w.st.lock = true; w.st.pidAlive = false; w.fsx.journal = J({ updated: 't1' }); };
    await w.V.startUpdate();
    return await until(() => /engine failure/.test(w.line() || ''), 2500) || 'polls forever, line=' + w.line();
  },
  'a slow but living engine is not declared unresponsive': async () => {
    const w = world(); w.st.onLaunch = () => { w.st.lock = true; };
    await w.V.startUpdate(); await sleep(250);
    return !/No response/.test(w.line() || '') || 'declared No response with the lock held by a live engine';
  },
  'a cancel left over from an earlier run does not reach the next one': async () => {
    const w = world(); w.fsx.cancel = ''; let seen = null; w.st.onLaunch = () => { seen = 'cancel' in w.fsx; };
    await w.V.startUpdate(); return seen === false || 'the engine would have cancelled the new run at once';
  },
  'two quick toggles both persist': async () => {
    const w = world(); await w.V.readConfig();
    await Promise.all([w.V.writeConfig({ auto_on_reboot: '1' }), w.V.writeConfig({ silent_update: '1' })]);
    return (/auto_on_reboot=1/.test(w.fsx.config) && /silent_update=1/.test(w.fsx.config)) || 'lost one: ' + w.fsx.config.replace(/\n/g, ' ');
  },
  'a write after a failed read never wipes source/profile': async () => {
    const w = world(); w.st.failRead = true; await w.V.readConfig();
    await w.V.writeConfig({ silent_update: '1' }).catch(() => {});
    return (/source=/.test(w.fsx.config) && /profile=/.test(w.fsx.config)) || 'config became: ' + w.fsx.config.replace(/\n/g, ' ');
  },
  'a write keeps comments in the config': async () => {
    const w = world(); w.fsx.config = '# keep me\n' + w.fsx.config; await w.V.readConfig(); await w.V.writeConfig({ silent_update: '1' });
    return /# keep me/.test(w.fsx.config) || 'comment dropped';
  },
  'switching the language back to English resets the widget': async () => {
    const w = world({ i18n: { checkBtn: 'Procurar', automation: 'Automacao' } }), p = new El('div');
    await w.V.mountUpdatesPanel(p); w.V.applyI18n({}); await sleep(20);
    return /Check for updates/.test(p.innerHTML) || 'still in the previous language';
  },
  'a language switch keeps an unsaved source': async () => {
    const w = world(), p = new El('div'); await w.V.mountUpdatesPanel(p);
    const f = p.querySelector('.vdlu-fld [data-cfg=source]'); f.value = 'https://typed'; f.fire('input');
    w.V.applyI18n({ checkBtn: 'X' }); w.V.applyI18n({ checkBtn: 'Y' }); await sleep(30);
    return p.querySelector('.vdlu-fld [data-cfg=source]').value === 'https://typed' || 'typed value was discarded';
  },
  'the Cancel button survives the repaints (a slow tap is not lost)': async () => {
    const w = world(); let n = 1; w.st.onLaunch = () => { w.st.lock = true; w.fsx.journal = J({ updated: 't1' }); };
    await w.V.startUpdate(); await sleep(30);
    const b = w.toast().querySelector('[data-r=ft]').children[0]; w.fsx.journal = J({ updated: 't2', done: ++n }); await sleep(40);
    if (w.toast().querySelector('[data-r=ft]').children[0] !== b) return 'the button was rebuilt';
    b.fire('click'); await sleep(20); return 'cancel' in w.fsx || 'the tap did not request the cancel';
  },
  'cancelled while preparing: the engine is never launched': async () => {
    const w = world(); const p = w.V.startUpdate(); w.V.cancel(); await p; await sleep(30);
    return (w.st.launches.length === 0 && /Cancelled/.test(w.line() || '')) || 'launches=' + w.st.launches.length + ' line=' + w.line();
  },
  'reopening the WebUI over a live run follows it': async () => {
    const w = world(); w.st.lock = true; w.fsx.journal = J({}); await w.V.onWebUIOpen();
    w.fsx.journal = J({ state: 'PENDING_REBOOT', updated: 't2' });
    return await until(() => /needs a reboot/.test(w.line() || '')) || 'line=' + w.line();
  },
  'a buttons label and a finished line follow the language': async () => {
    const w = world(); w.fsx.journal = J({ state: 'ERROR', error: 'x' }); await w.V.startUpdate(); await until(() => /Error/.test(w.line() || ''));
    w.V.applyI18n({ error: 'Erro', retry: 'Repetir' });
    return (/Erro</.test(w.line()) && w.toast().querySelector('[data-r=ft]').children[0].textContent === 'Repetir') || w.line();
  },
  'a resume whose plan was discarded never claims success': async () => {
    const w = world(); w.fsx.journal = J({ state: 'APPLYING', phase: 'apply' }); await w.V.onWebUIOpen();
    w.st.onLaunch = () => { delete w.fsx.journal; };
    await w.V.resume(); await until(() => /Up to date|verified/.test(w.line() || ''));
    return /Up to date/.test(w.line() || '') || 'user saw: ' + w.line();
  },
  'an old DONE under a busy lock is not a success': async () => {
    const w = world(); w.fsx.journal = J({ state: 'DONE', phase: 'commit', done: 4 }); w.st.checkOut = '{"ok":false,"error":"busy"}';
    await w.V.startUpdate(); await until(() => /verified|already running/.test(w.line() || ''));
    return /already running/.test(w.line() || '') || 'user saw: ' + w.line();
  },
  'saving one field never writes the ones not loaded': async () => {
    const w = world(); w.st.failRead = true; const p = new El('div'); await w.V.mountUpdatesPanel(p); w.st.failRead = false;
    const f = p.querySelector('[data-cfg=net_policy]'); f.value = 'wifi'; f.fire('change'); p.querySelector('[data-a=save]').fire('click'); await sleep(60);
    return (/source=file/.test(w.fsx.config) && /profile=hardened/.test(w.fsx.config) && /net_policy=wifi/.test(w.fsx.config)) || w.fsx.config;
  },
  'a journal that can never be read ends with a verdict': async () => {
    const w = world(); w.st.onLaunch = () => { w.fsx.journal = '{half'; }; await w.V.startUpdate();
    return await until(() => /No response/.test(w.line() || '')) || 'line=' + w.line();
  },
  'a lost launch answer is not a failed start': async () => {
    const w = world(); w.V._config.execTimeoutMs = 60; w.st.onLaunch = () => { w.st.lock = true; w.fsx.journal = J({ state: 'PENDING_REBOOT', updated: 't1' }); };
    w.st.loseLaunch = true; await w.V.startUpdate();
    return await until(() => /needs a reboot/.test(w.line() || '')) || 'user saw: ' + w.line();
  },
  'absent boot-retry keys show what the engine assumes': async () => {
    const w = world(), p = new El('div'); await w.V.mountUpdatesPanel(p);
    const v = (k) => p.querySelector('[data-cfg=' + k + ']').value;
    return (v('boot_retry_interval') === '30' && v('boot_retry_minutes') === '0') || v('boot_retry_interval') + '/' + v('boot_retry_minutes');
  },
  'one lost bridge callback does not freeze the poll': async () => {
    const w = world(); w.st.onLaunch = () => { w.st.lock = true; w.fsx.journal = J({ updated: 't1' }); };
    await w.V.startUpdate(); await sleep(30); w.st.loseNext = true; await sleep(30);
    w.fsx.journal = J({ state: 'PENDING_REBOOT', updated: 't2' });
    return await until(() => /needs a reboot/.test(w.line() || '')) || 'frozen at: ' + w.line();
  },
  'a toggle tapped before the config loads keeps the config': async () => {
    const w = world(); w.st.delay = 40; const p = new El('div'), m = w.V.mountUpdatesPanel(p);
    p.querySelector('[data-cfg=silent_update]').fire('click'); await m; await sleep(250);
    return (/source=/.test(w.fsx.config) && /silent_update=1/.test(w.fsx.config)) || w.fsx.config;
  },
  'concurrent checks share one engine call': async () => {
    const w = world(); await Promise.all([w.V.check(), w.V.check()]); return w.st.checks === 1 || 'ran ' + w.st.checks + ' checks on the same result file';
  },
  'the toast of the one-time download does not outlive a manual check': async () => {
    const w = slim(), p = new El('div'); await w.V.mountUpdatesPanel(p); p.querySelector('[data-a=check]').fire('click');
    if (!await until(() => /Up to date/.test(p.querySelector('[data-a=result]').innerHTML))) return 'the check never answered';
    return w.line() === null || 'still showing: ' + w.line();
  },
  'a cancel while preparing keeps its verdict on screen': async () => {
    let go; const w = slim(new Promise((r) => { go = r; })), pr = w.V.startUpdate(); w.V.cancel(); await sleep(60); const during = w.line(); go(); await pr; await sleep(80);
    return (/Cancelled/.test(during || '') && /Cancelled/.test(w.line() || '') && w.st.launches.length === 0) || 'during=' + during + ' after=' + w.line();
  },
  'a bridge that stops answering ends with a verdict': async () => {
    const w = world(); w.st.onLaunch = () => { w.st.lock = true; w.fsx.journal = J({ updated: 't1' }); };   // the default 60 s deadline: no read ever answers
    await w.V.startUpdate(); await sleep(30); w.V._config.exec = () => new Promise(() => {});
    return await until(() => /No response/.test(w.line() || ''), 2500) || 'polls forever at: ' + w.line();
  },
  'a toggle tapped before the config loads shows what was saved': async () => {
    const w = world(); w.st.delay = 40; const p = new El('div'), m = w.V.mountUpdatesPanel(p), sw = p.querySelector('[data-cfg=silent_update]');
    sw.fire('click'); await m; await sleep(300);
    return (/silent_update=1/.test(w.fsx.config) && sw.classList.contains('on')) || 'config has 1, the switch shows off';
  },
  'a bad number goes back to what the engine assumes': async () => {
    const w = world(), p = new El('div'); await w.V.mountUpdatesPanel(p); const n = p.querySelector('[data-cfg=boot_retry_interval]');
    n.value = 'abc'; n.fire('change'); return n.value === '30' || 'left as: ' + JSON.stringify(n.value);
  },
  'a config write on a full disk leaves the config whole (real shell)': async () => {
    const w = world(); await w.V.writeConfig({ silent_update: '1' });
    const d = fs.mkdtempSync(path.join(os.tmpdir(), 'vdlu-')), bin = path.join(d, 'bin'); fs.mkdirSync(bin);
    try {
      fs.writeFileSync(path.join(d, 'config'), 'source=https://x\nprofile=hardened\n');
      fs.writeFileSync(path.join(bin, 'cat'), '#!/bin/sh\nprintf "source=ht"\nexit 1\n', { mode: 0o755 });   // writes half and fails
      const cmd = w.st.lastWrite.split("'" + D + '/').join("'" + d + '/');
      const run = (PATH) => cp.spawnSync('sh', ['-c', cmd], { env: { PATH } });
      const full = run(bin + ':' + process.env.PATH), after = fs.readFileSync(path.join(d, 'config'), 'utf8');
      if (full.status === 0 || !/profile=hardened/.test(after) || fs.existsSync(path.join(d, 'config.tmp'))) return 'rc=' + full.status + ' config=' + JSON.stringify(after);
      return (run(process.env.PATH).status === 0 && /silent_update=1/.test(fs.readFileSync(path.join(d, 'config'), 'utf8'))) || 'the normal write no longer works';
    } finally { fs.rmSync(d, { recursive: true, force: true }); }
  },
  'two quick taps on a switch never show the first one again': async () => {
    const w = world(); const p = new El('div'); await w.V.mountUpdatesPanel(p); const sw = p.querySelector('[data-cfg=silent_update]');
    w.st.delay = 30; sw.fire('click'); await sleep(5); sw.fire('click'); let flick = false;
    for (let i = 0; i < 60; i++) { await sleep(10); if (sw.classList.contains('on')) flick = true; }
    return (!flick && /silent_update=0/.test(w.fsx.config)) || (flick ? 'the switch went back on' : 'config: ' + w.fsx.config);
  },
  'the automatic check does not wipe the verdict of an update the user ran': async () => {
    const w = world(); w.fsx.config += 'auto_on_webui_open=1\n'; let hold = setInterval(() => { delete w.fsx['check.json']; }, 1);
    w.V.onWebUIOpen(); await until(() => w.st.checks);
    w.st.onLaunch = () => { w.fsx.journal = J({ state: 'DONE', phase: 'commit', updated: 't2' }); }; await w.V.startUpdate();
    if (!await until(() => /applied|Updated/i.test(w.line() || ''))) { clearInterval(hold); return 'the update never showed its verdict: ' + w.line(); }
    const verdict = w.line(); clearInterval(hold); w.fsx['check.json'] = w.st.checkOut; await sleep(400);
    return w.line() === verdict || 'the verdict "' + verdict + '" became: ' + w.line();
  },
  'the lock question, asked to a real shell': async () => {
    const w = world(); w.st.onLaunch = () => { w.st.lock = true; }; await w.V.startUpdate(); if (!await until(() => w.st.lastLock)) return 'the widget never asked';
    const d = fs.mkdtempSync(path.join(os.tmpdir(), 'vdlu-')), L = path.join(d, 'lock.d'), cmd = w.st.lastLock.split("'" + D + '/').join("'" + d + '/');
    const ask = () => cp.spawnSync('sh', ['-c', cmd]).stdout.toString().trim(), boot = fs.readFileSync('/proc/sys/kernel/random/boot_id', 'utf8');
    const lock = (files, old) => { fs.rmSync(L, { recursive: true, force: true }); fs.mkdirSync(L); for (const k in files) fs.writeFileSync(path.join(L, k), files[k]); if (old) fs.utimesSync(L, new Date(Date.now() - 600e3), new Date(Date.now() - 600e3)); };
    try {
      const got = [];
      got.push(ask());                                                    // no lock
      lock({ pid: String(process.pid), boot }); got.push(ask());           // held by a living process of this boot
      lock({ pid: '999999999', boot }); got.push(ask());                   // the holder died
      lock({ pid: String(process.pid), boot: 'another-boot' }); got.push(ask());   // same number, an earlier boot
      lock({}); got.push(ask());                                           // an acquirer mid-write
      lock({}, true); got.push(ask());                                     // it died before writing its pid
      const st = fs.readFileSync('/proc/' + process.pid + '/stat', 'utf8'), start = st.slice(st.lastIndexOf(') ') + 2).split(' ')[19];
      lock({ pid: String(process.pid), boot, start }); got.push(ask());     // the holder, by pid and start time
      lock({ pid: String(process.pid), boot, start: '1' }); got.push(ask());   // the pid now names another process
      return got.join('') === 'GRGGRGRG' || 'answers: ' + got.join('');
    } finally { fs.rmSync(d, { recursive: true, force: true }); }
  },
  'saving the source drops the result of the previous one': async () => {
    const w = world(), p = new El('div'); await w.V.mountUpdatesPanel(p); p.querySelector('[data-a=check]').fire('click');
    const box = p.querySelector('[data-a=result]'); if (!await until(() => /Up to date/.test(box.innerHTML))) return 'the check never answered';
    const f = p.querySelector('[data-cfg=source]'); f.value = 'https://other'; f.fire('input'); p.querySelector('[data-a=save]').fire('click'); await sleep(60);
    return box.hidden === true || 'the old result is still shown';
  },
  'changing the source during a check asks the new source': async () => {
    // the old source answers late, once with a result and once with a failure
    for (const late of ['{"ok":true,"update":true,"from":5,"to":77,"fetch":3}', 'not json']) for (const auto of [false, true]) {
      const w = world(), p = new El('div'); if (auto) w.fsx.config += 'auto_on_webui_open=1\n';
      let hold = setInterval(() => { delete w.fsx['check.json']; }, 1);
      await w.V.mountUpdatesPanel(p); const box = p.querySelector('[data-a=result]');
      if (auto) w.V.onWebUIOpen(); else p.querySelector('[data-a=check]').fire('click');
      if (!await until(() => w.st.checks)) { clearInterval(hold); return 'no check ran'; }
      await sleep(20);
      const f = p.querySelector('[data-cfg=source]'), fresh = w.st.checkOut; f.value = 'https://other'; f.fire('input'); p.querySelector('[data-a=save]').fire('click');
      await until(() => /other/.test(w.fsx.config)); await sleep(20);
      clearInterval(hold); w.fsx['check.json'] = late; w.st.checkOut = fresh;
      if (!await until(() => /Up to date/.test(box.innerHTML) && !box.hidden)) return (auto ? 'automatic' : 'button') + ', late ' + late.slice(0, 8) + ': shows ' + box.innerHTML.slice(0, 90);
      if (w.st.launches.length) return 'an update of the old source was started';
    }
    return true;
  },
  'a check whose bridge died gives up in a few reads': async () => {
    const w = world(), p = new El('div'); await w.V.mountUpdatesPanel(p); w.V.init({ execTimeoutMs: 40 });
    const box = p.querySelector('[data-a=result]'); let hold = setInterval(() => { delete w.fsx['check.json']; }, 1);
    p.querySelector('[data-a=check]').fire('click'); if (!await until(() => w.st.checks)) { clearInterval(hold); return 'no check ran'; }
    const dead = setInterval(() => { w.st.loseNext = true; }, 0); w.st.loseNext = true;
    const ok = await until(() => /No response/.test(box.innerHTML), 1200); clearInterval(dead); clearInterval(hold);
    return ok || 'still waiting: ' + box.innerHTML.slice(0, 80);
  },
  'a deferred update says why in the language of the user': async () => {
    const w = world(); w.V.init({ i18n: { deferredSub: 'REDE', deferredBusy: 'OCUPADO' } });
    for (const [cur, want] of [['waiting for wifi network', 'REDE'], ['', 'REDE'], ['module busy', 'OCUPADO'], ['another reason', 'another reason']]) {
      w.st.onLaunch = () => { w.fsx.journal = J({ state: 'DEFERRED', current: cur, updated: 't' + want }); }; await w.V.startUpdate();
      if (!await until(() => (w.line() || '').includes(want))) return JSON.stringify(cur) + ' shows: ' + w.line();
    }
    return true;
  },
};
// a slim module: an https source and no curl on the device, so the first check downloads it
function slim(gate) {
  const w = world({ abi: 'arm64-v8a', fetch: async () => { await gate; return { ok: true, text: async () => '{}', arrayBuffer: async () => new Uint8Array(10).buffer }; } });
  w.fsx.config = 'source=https://h/feed/mod\nprofile=hardened\n'; return w;
}
(async () => {
  let bad = 0;
  for (const [n, f] of Object.entries(cases)) { let r; try { r = await Promise.race([f(), sleep(6000).then(() => 'timeout')]); } catch (e) { r = e.stack; } if (r === true) console.log('ok   ' + n); else { bad++; console.log('FAIL ' + n + '\n       ' + r); } }
  console.log((Object.keys(cases).length - bad) + '/' + Object.keys(cases).length + ' pass'); process.exit(bad ? 1 : 0);
})();
