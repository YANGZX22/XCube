// Invoked by ArkWeb in the top document. Only the command arguments come from the tool.
function inspectBrowserDocument(q) {
  const encode = JSON.stringify;
  const key = Symbol.for('xcube.browser.inspection');
  const maxEntries = 1500;
  const fail = error => encode({ error });
  if (Date.now() >= q.deadline) return fail('expired');
  if (!/^https?:$/.test(location.protocol)) return fail('no_page');

  let state = document[key];
  if (!state || state.scope !== q.scope) {
    if (q.action === 'read_source') return fail('stale_resource');
    state = { scope: q.scope, resources: new Map(), urls: new Map(), inline: new WeakMap(), cached: null, pending: null };
    Object.defineProperty(document, key, { value: state, configurable: true });
  }
  const page = { url: location.href.slice(0, 8192), title: document.title.slice(0, 1000), start: q.start };
  function textPage(text, format, representation, limited = false) {
    const end = Math.min(text.length, q.sourceLimit, q.start + q.max_chars);
    return encode({ ...page, format, representation, resource_id: q.resource_id,
      text: text.slice(q.start, end), has_more: end < Math.min(text.length, q.sourceLimit),
      limited: limited || text.length > q.sourceLimit });
  }
  function resourceUrl(raw) {
    if (!raw || raw.length > 8192) return '';
    try {
      const url = new URL(raw, document.baseURI);
      if (!/^https?:$/.test(url.protocol) || url.username || url.password) return '';
      url.hash = '';
      return url.href;
    } catch (_) { return ''; }
  }
  function displayUrl(url) {
    return url.replace(/^(https?:\/\/|\/\/)[^/?#@]*@/i, '$1').replace(/\?[^#]*/, '?…').slice(0, 1024);
  }

  if (q.action === 'inspect_dom') {
    let root;
    try { root = q.selector ? document.querySelector(q.selector) : document.documentElement; }
    catch (_) { return fail('invalid_selector'); }
    if (!root) return fail('no_match');
    const chunks = [];
    const target = Math.min(q.start + q.max_chars + 1, q.sourceLimit + 1);
    const voidTags = new Set(['area', 'base', 'br', 'col', 'embed', 'hr', 'img', 'input', 'link', 'meta', 'param', 'source', 'track', 'wbr']);
    let length = 0, visited = 0, limited = false;
    function append(value) {
      const part = value.slice(0, target - length);
      chunks.push(part);
      length += part.length;
    }
    function escape(value) {
      return value.slice(0, target - length).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/"/g, '&quot;');
    }
    function visit(node, depth) {
      if (++visited > 40000 || depth > 256) { limited = true; return; }
      if (node.nodeType === Node.TEXT_NODE) { append(escape(node.nodeValue)); return; }
      if (node.nodeType !== Node.ELEMENT_NODE) return;
      const tag = node.localName;
      append('<' + tag);
      for (const attr of node.attributes) {
        if (length >= target) return;
        const name = attr.name.toLowerCase();
        if (['value', 'checked', 'selected', 'nonce', 'srcdoc', 'srcset'].includes(name)) continue;
        if (tag === 'meta' && name === 'content' && /token|csrf|nonce|secret/i.test(node.name)) continue;
        let value = attr.value;
        if (/^(href|src|action|formaction|poster|xlink:href)$/.test(name)) {
          value = /^(data|blob|javascript):/i.test(value) ? value.split(':', 1)[0] + ':…' : displayUrl(value);
        }
        append(' ' + attr.name + '="' + escape(value) + '"');
      }
      append('>');
      if (voidTags.has(tag)) return;
      // Inline code is available separately. Never serialize a live editor or nested browsing context.
      if (!['script', 'style', 'iframe', 'textarea'].includes(tag) && !node.isContentEditable &&
        !(node === root && root.closest('textarea'))) {
        for (let child = node.firstChild; child && length < target && !limited; child = child.nextSibling) visit(child, depth + 1);
      }
      if (length < target && !limited) append('</' + tag + '>');
    }
    visit(root, 0);
    return textPage(chunks.join(''), 'html', 'live_dom', limited);
  }

  if (q.action === 'list_resources') {
    let limited = false;
    function record(url, element, kind, format) {
      const index = url ? state.urls : state.inline;
      const identity = url || element;
      let item = index.get(identity);
      if (!item) {
        if (state.resources.size >= maxEntries) { limited = true; return null; }
        const id = 'r-' + q.scope + ':' + (state.resources.size + 1);
        item = { id, url, element: url ? null : element, kind, format, initiator: '', duration: 0, bytes: 0 };
        index.set(identity, item);
        state.resources.set(id, item);
      } else if (format) {
        item.kind = kind;
        item.format = format;
      }
      return item;
    }
    const nodes = document.querySelectorAll('script,style,link[href],img,iframe[src],video,audio,source[src]');
    for (const el of nodes) {
      const tag = el.localName;
      let raw = el.currentSrc || el.getAttribute('src'), kind = 'other', format = '';
      if (tag === 'script') {
        kind = 'script';
        const type = (el.getAttribute('type') || '').trim().toLowerCase();
        if (!type || type === 'module' || /(?:java|ecma)script/.test(type)) format = 'javascript';
        else if (/json|importmap|speculationrules/.test(type)) format = 'json';
        else if (!el.hasAttribute('src')) format = 'text';
      } else if (tag === 'style') {
        kind = 'stylesheet'; format = 'css';
      } else if (tag === 'link') {
        raw = el.getAttribute('href');
        if (el.relList.contains('stylesheet') || el.as === 'style') { kind = 'stylesheet'; format = 'css'; }
        else if (el.relList.contains('modulepreload') || el.as === 'script') { kind = 'script'; format = 'javascript'; }
        else if (el.relList.contains('icon') || el.as === 'image') kind = 'image';
        else if (el.as === 'font') kind = 'font';
        else if (!el.relList.contains('preload')) continue;
      } else if (tag === 'img') kind = 'image';
      else if (tag === 'iframe') kind = 'document';
      else kind = 'media';
      const url = resourceUrl(raw);
      if (url) record(url, null, kind, format);
      else if (tag === 'style' || (tag === 'script' && !el.hasAttribute('src'))) record('', el, kind, format);
      if (limited) break;
    }
    for (const timing of performance.getEntriesByType('resource')) {
      const url = resourceUrl(timing.name);
      if (!url) continue;
      const type = timing.initiatorType;
      let kind = 'other', format = '';
      if (type === 'script') { kind = 'script'; format = 'javascript'; }
      else if (type === 'css' && /\.css$/i.test(new URL(url).pathname)) { kind = 'stylesheet'; format = 'css'; }
      else if (/^(img|image)$/.test(type)) kind = 'image';
      else if (/\.(woff2?|ttf|otf)$/i.test(new URL(url).pathname)) kind = 'font';
      else if (type === 'xmlhttprequest' || type === 'fetch' || type === 'beacon') kind = 'request';
      else if (type === 'iframe') kind = 'document';
      else if (type === 'video' || type === 'audio') kind = 'media';
      const item = record(url, null, kind, format);
      if (!item) break;
      if (!item.initiator) {
        item.initiator = type;
        item.duration = Math.round(timing.duration);
        item.bytes = timing.transferSize || 0;
      }
    }
    const items = Array.from(state.resources.values()).filter(item =>
      (!item.element || item.element.isConnected) && (!q.resource_type || q.resource_type === item.kind));
    const resources = items.slice(q.start, q.start + q.limit).map(item => ({
      resource_id: item.id, kind: item.kind, url: displayUrl(item.url), inline: !item.url, readable: !!item.format,
      element_id: item.element ? item.element.id.slice(0, 160) : '',
      initiator: item.initiator, duration_ms: item.duration, transfer_bytes: item.bytes
    }));
    return encode({ ...page, resources, has_more: q.start + resources.length < items.length, limited });
  }

  const resource = state.resources.get(q.resource_id);
  if (!resource) return fail('stale_resource');
  if (!resource.format) return fail('metadata_only');
  if (resource.element) {
    const el = resource.element;
    if (!el.isConnected || (el.localName === 'script' && el.hasAttribute('src'))) return fail('stale_resource');
    return textPage(el.textContent || '', resource.format, 'inline');
  }
  if (state.cached && state.cached.id === resource.id) {
    return textPage(state.cached.text, resource.format, state.cached.representation, state.cached.limited);
  }

  // ArkWeb returns synchronous JS values. Start a bounded browser fetch and let the host collect its result.
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), Math.max(1, q.deadline - Date.now()));
  const job = { id: q.job, abort: () => controller.abort(), result: null };
  state.pending = job;
  function cacheSource(text, representation, limited) {
    if (state.pending === job) state.cached = { id: resource.id, text, limited, representation };
    return textPage(text, resource.format, representation, limited);
  }
  function cssRulesSource() {
    if (resource.format !== 'css') return null;
    try {
      const sheet = Array.from(document.styleSheets).find(item => resourceUrl(item.href) === resource.url);
      if (!sheet) return null;
      const rules = sheet.cssRules, chunks = [];
      let length = 0;
      for (let i = 0; i < rules.length; i++) {
        const line = rules[i].cssText + '\n';
        chunks.push(line.slice(0, q.sourceLimit - length));
        length += line.length;
        if (length > q.sourceLimit) break;
      }
      return cacheSource(chunks.join(''), 'cssom', length > q.sourceLimit);
    } catch (_) { return null; }
  }
  async function loadSource() {
    const response = await fetch(resource.url, { mode: 'cors', credentials: 'same-origin', cache: 'force-cache',
      referrerPolicy: 'no-referrer', signal: controller.signal });
    if (!response.ok) return cssRulesSource() || fail('http_' + response.status);
    const type = response.headers.get('content-type') || '';
    const mime = type.split(';')[0].trim().toLowerCase();
    if (!/^(text\/plain|text\/css|(?:text|application)\/(?:x-)?(?:java|ecma)script|application\/(?:[\w.+-]+\+)?json)$/.test(mime)) {
      return cssRulesSource() || fail('not_code');
    }
    const charset = /charset\s*=\s*["']?([^;"'\s]+)/i.exec(type);
    let decoder;
    try { decoder = new TextDecoder(charset ? charset[1] : 'utf-8'); } catch (_) { decoder = new TextDecoder(); }
    const chunks = [];
    let bytes = 0, limited = false;
    if (response.body) {
      const reader = response.body.getReader();
      try {
        for (;;) {
          const chunk = await reader.read();
          if (chunk.done) { chunks.push(decoder.decode()); break; }
          const remaining = q.sourceLimit - bytes;
          chunks.push(decoder.decode(chunk.value.subarray(0, remaining), { stream: true }));
          bytes += chunk.value.byteLength;
          if (bytes > q.sourceLimit) { limited = true; controller.abort(); break; }
        }
      } finally { reader.releaseLock(); }
    }
    return cacheSource(chunks.join(''), 'resource_fetch', limited);
  }
  loadSource().then(result => { job.result = result; }, () => {
    job.result = controller.signal.aborted ? fail('expired') : (cssRulesSource() || fail('fetch_blocked'));
  }).finally(() => clearTimeout(timer));
  return encode({ pending: true });
}
