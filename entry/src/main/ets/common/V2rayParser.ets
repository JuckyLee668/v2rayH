import { buffer } from '@kit.ArkTS';
import { ServerConfig } from '../model/ServerConfig';

interface VmessJson {
  ps?: string;
  add?: string;
  port?: string;
  id?: string;
  aid?: string;
  scy?: string;
  net?: string;
  type?: string;
  host?: string;
  path?: string;
  tls?: string;
  sni?: string;
  fp?: string;
  alpn?: string;
}

function b64Decode(input: string): string {
  let clean = input.replace(/-/g, '+').replace(/_/g, '/');
  let pad = clean.length % 4;
  if (pad === 2) {
    clean += '==';
  } else if (pad === 3) {
    clean += '=';
  }
  try {
    return buffer.from(clean, 'base64').toString('utf-8');
  } catch (e) {
    return '';
  }
}

function b64Encode(input: string): string {
  return buffer.from(input, 'utf-8').toString('base64');
}

function defaultNodeName(s: ServerConfig): string {
  return s.name.length > 0 ? s.name : (s.address + ':' + s.port.toString());
}

function appendParam(q: string[], key: string, val: string): void {
  if (val.length > 0) {
    q.push(key + '=' + encodeURIComponent(val));
  }
}

export function buildShareLink(s: ServerConfig): string {
  if (s.protocol === 'vless') {
    let q: string[] = [];
    q.push('security=' + (s.security.length > 0 ? s.security : 'none'));
    q.push('encryption=none');
    appendParam(q, 'flow', s.flow);
    appendParam(q, 'sni', s.sni);
    appendParam(q, 'fp', s.fp);
    appendParam(q, 'pbk', s.pbk);
    appendParam(q, 'sid', s.sid);
    if (s.spx.length > 0 && s.spx !== '/') {
      appendParam(q, 'spx', s.spx);
    }
    appendParam(q, 'type', s.network.length > 0 ? s.network : 'tcp');
    if (s.headerType.length > 0 && s.headerType !== 'none') {
      appendParam(q, 'headerType', s.headerType);
    }
    appendParam(q, 'seed', s.seed);
    appendParam(q, 'path', s.path);
    appendParam(q, 'host', s.host);
    if (s.insecure) {
      q.push('allowInsecure=1');
    }
    return 'vless://' + s.uuid + '@' + s.address + ':' + s.port.toString()
      + '?' + q.join('&') + '#' + encodeURIComponent(defaultNodeName(s));
  }
  if (s.protocol === 'vmess') {
    let v: VmessJson = {};
    v.ps = defaultNodeName(s);
    v.add = s.address;
    v.port = s.port.toString();
    v.id = s.uuid;
    v.aid = s.alterId.toString();
    v.scy = s.scy.length > 0 ? s.scy : 'auto';
    v.net = s.network.length > 0 ? s.network : 'tcp';
    v.type = s.headerType.length > 0 ? s.headerType : 'none';
    v.host = s.host;
    v.path = s.path;
    v.tls = s.security === 'tls' ? 'tls' : '';
    v.sni = s.sni;
    v.fp = s.fp;
    v.alpn = s.alpn;
    return 'vmess://' + b64Encode(JSON.stringify(v));
  }
  if (s.protocol === 'trojan') {
    let q: string[] = [];
    q.push('security=' + (s.security.length > 0 ? s.security : 'tls'));
    appendParam(q, 'sni', s.sni);
    appendParam(q, 'fp', s.fp);
    appendParam(q, 'type', s.network.length > 0 && s.network !== 'tcp' ? s.network : '');
    appendParam(q, 'path', s.path);
    appendParam(q, 'host', s.host);
    if (s.insecure) {
      q.push('allowInsecure=1');
    }
    return 'trojan://' + encodeURIComponent(s.password) + '@' + s.address + ':' + s.port.toString()
      + '?' + q.join('&') + '#' + encodeURIComponent(defaultNodeName(s));
  }
  if (s.protocol === 'shadowsocks') {
    let method = s.method.length > 0 ? s.method : 'aes-128-gcm';
    return 'ss://' + b64Encode(method + ':' + s.password)
      + '@' + s.address + ':' + s.port.toString() + '#' + encodeURIComponent(defaultNodeName(s));
  }
  if (s.protocol === 'hy2') {
    let q: string[] = [];
    appendParam(q, 'sni', s.sni);
    if (s.insecure) {
      q.push('insecure=1');
    }
    appendParam(q, 'obfs', s.obfs);
    appendParam(q, 'obfs-password', s.obfsPassword);
    appendParam(q, 'alpn', s.alpn);
    appendParam(q, 'mport', s.ports);
    return 'hy2://' + encodeURIComponent(s.password) + '@' + s.address + ':' + s.port.toString()
      + (q.length > 0 ? ('?' + q.join('&')) : '') + '#' + encodeURIComponent(defaultNodeName(s));
  }
  if (s.protocol === 'tuic') {
    let q: string[] = [];
    appendParam(q, 'sni', s.sni);
    appendParam(q, 'alpn', s.alpn);
    appendParam(q, 'congestion_control', s.congestionControl);
    if (s.insecure) {
      q.push('allow_insecure=1');
    }
    return 'tuic://' + s.uuid + ':' + encodeURIComponent(s.password) + '@' + s.address + ':'
      + s.port.toString() + (q.length > 0 ? ('?' + q.join('&')) : '')
      + '#' + encodeURIComponent(defaultNodeName(s));
  }
  if (s.protocol === 'anytls') {
    let q: string[] = [];
    if (s.security === 'reality') {
      q.push('security=reality');
      appendParam(q, 'pbk', s.pbk);
      appendParam(q, 'sid', s.sid);
      appendParam(q, 'fp', s.fp);
      if (s.spx.length > 0 && s.spx !== '/') {
        appendParam(q, 'spx', s.spx);
      }
    }
    appendParam(q, 'sni', s.sni);
    if (s.insecure) {
      q.push('insecure=1');
    }
    appendParam(q, 'alpn', s.alpn);
    return 'anytls://' + encodeURIComponent(s.password) + '@' + s.address + ':'
      + s.port.toString() + (q.length > 0 ? ('?' + q.join('&')) : '')
      + '#' + encodeURIComponent(defaultNodeName(s));
  }
  if (s.protocol === 'http') {
    let q: string[] = [];
    if (s.security === 'tls') {
      q.push('security=tls');
    }
    appendParam(q, 'sni', s.sni);
    if (s.insecure) {
      q.push('insecure=1');
    }
    let auth = (s.username.length > 0 || s.password.length > 0)
      ? encodeURIComponent(s.username) + ':' + encodeURIComponent(s.password) + '@' : '';
    return 'http://' + auth + s.address + ':' + s.port.toString()
      + (q.length > 0 ? ('?' + q.join('&')) : '') + '#' + encodeURIComponent(defaultNodeName(s));
  }
  if (s.protocol === 'socks') {
    let q: string[] = [];
    if (s.security === 'tls') {
      q.push('security=tls');
    }
    appendParam(q, 'sni', s.sni);
    if (s.insecure) {
      q.push('insecure=1');
    }
    let auth = (s.username.length > 0 || s.password.length > 0)
      ? encodeURIComponent(s.username) + ':' + encodeURIComponent(s.password) + '@' : '';
    return 'socks://' + auth + s.address + ':' + s.port.toString()
      + (q.length > 0 ? ('?' + q.join('&')) : '') + '#' + encodeURIComponent(defaultNodeName(s));
  }
  return '';
}

function getParam(query: string, key: string): string {
  if (query.length === 0) {
    return '';
  }
  let parts = query.split('&');
  for (let i = 0; i < parts.length; i++) {
    let eq = parts[i].indexOf('=');
    if (eq > 0 && parts[i].substring(0, eq) === key) {
      return decodeURIComponent(parts[i].substring(eq + 1));
    }
  }
  return '';
}

function splitName(link: string, schemeLen: number): string[] {
  let body = link.substring(schemeLen);
  let name = '';
  let hashIdx = body.indexOf('#');
  if (hashIdx >= 0) {
    name = decodeURIComponent(body.substring(hashIdx + 1));
    body = body.substring(0, hashIdx);
  }
  let query = '';
  let qIdx = body.indexOf('?');
  if (qIdx >= 0) {
    query = body.substring(qIdx + 1);
    body = body.substring(0, qIdx);
  }
  return [body, query, name];
}

function parseHostPort(hp: string): string[] {
  let colonIdx = hp.lastIndexOf(':');
  if (colonIdx < 0) {
    return ['', '0'];
  }
  return [hp.substring(0, colonIdx), hp.substring(colonIdx + 1)];
}

function parseVless(link: string): ServerConfig | undefined {
  let parts = splitName(link, 'vless://'.length);
  let atIdx = parts[0].lastIndexOf('@');
  if (atIdx < 0) {
    return undefined;
  }
  let s = new ServerConfig();
  s.protocol = 'vless';
  s.uuid = parts[0].substring(0, atIdx);
  let hp = parseHostPort(parts[0].substring(atIdx + 1));
  s.address = hp[0];
  s.port = parseInt(hp[1], 10);
  s.name = parts[2].length > 0 ? parts[2] : (s.address + ':' + s.port.toString());
  s.flow = getParam(parts[1], 'flow');
  s.security = getParam(parts[1], 'security');
  if (s.security.length === 0) { s.security = 'none'; }
  s.sni = getParam(parts[1], 'sni');
  s.fp = getParam(parts[1], 'fp');
  s.pbk = getParam(parts[1], 'pbk');
  s.sid = getParam(parts[1], 'sid');
  let spx = getParam(parts[1], 'spx');
  s.spx = spx.length > 0 ? spx : '/';
  s.network = getParam(parts[1], 'type');
  if (s.network.length === 0) { s.network = 'tcp'; }
  s.headerType = getParam(parts[1], 'headerType');
  if (s.headerType.length === 0) { s.headerType = 'none'; }
  s.path = getParam(parts[1], 'path');
  s.host = getParam(parts[1], 'host');
  s.seed = getParam(parts[1], 'seed');
  let vins = getParam(parts[1], 'allowInsecure');
  if (vins.length === 0) {
    vins = getParam(parts[1], 'insecure');
  }
  if (vins === '1' || vins === 'true') {
    s.insecure = true;
  }
  return s;
}

function parseVmess(link: string): ServerConfig | undefined {
  let json = b64Decode(link.substring('vmess://'.length));
  if (json.length === 0) {
    return undefined;
  }
  let v = JSON.parse(json) as VmessJson;
  let s = new ServerConfig();
  s.protocol = 'vmess';
  s.name = v.ps ? v.ps : (v.add ? v.add : 'vmess');
  s.address = v.add ? v.add : '';
  s.port = v.port ? parseInt(v.port, 10) : 0;
  s.uuid = v.id ? v.id : '';
  s.alterId = v.aid ? parseInt(v.aid, 10) : 0;
  s.network = v.net ? v.net : 'tcp';
  s.headerType = v.type ? v.type : 'none';
  s.host = v.host ? v.host : '';
  s.path = v.path ? v.path : '';
  s.sni = v.sni ? v.sni : '';
  s.fp = v.fp ? v.fp : '';
  s.alpn = v.alpn ? v.alpn : '';
  s.scy = v.scy ? v.scy : '';
  s.security = (v.tls && v.tls.length > 0) ? 'tls' : 'none';
  return s;
}

function parseTrojan(link: string): ServerConfig | undefined {
  let parts = splitName(link, 'trojan://'.length);
  let atIdx = parts[0].lastIndexOf('@');
  if (atIdx < 0) {
    return undefined;
  }
  let s = new ServerConfig();
  s.protocol = 'trojan';
  s.password = decodeURIComponent(parts[0].substring(0, atIdx));
  let hp = parseHostPort(parts[0].substring(atIdx + 1));
  s.address = hp[0];
  s.port = parseInt(hp[1], 10);
  s.name = parts[2].length > 0 ? parts[2] : (s.address + ':' + s.port.toString());
  s.security = getParam(parts[1], 'security');
  if (s.security.length === 0) { s.security = 'tls'; }
  s.sni = getParam(parts[1], 'sni');
  s.fp = getParam(parts[1], 'fp');
  s.network = getParam(parts[1], 'type');
  if (s.network.length === 0) { s.network = 'tcp'; }
  s.path = getParam(parts[1], 'path');
  s.host = getParam(parts[1], 'host');
  let tins = getParam(parts[1], 'allowInsecure');
  if (tins.length === 0) {
    tins = getParam(parts[1], 'insecure');
  }
  if (tins === '1' || tins === 'true') {
    s.insecure = true;
  }
  return s;
}

function parseSs(link: string): ServerConfig | undefined {
  let s = new ServerConfig();
  s.protocol = 'shadowsocks';
  let body = link.substring('ss://'.length);
  let hashIdx = body.indexOf('#');
  if (hashIdx >= 0) {
    s.name = decodeURIComponent(body.substring(hashIdx + 1));
    body = body.substring(0, hashIdx);
  }
  let atIdx = body.lastIndexOf('@');
  let methodPwd = '';
  let hpStr = '';
  if (atIdx >= 0) {
    methodPwd = b64Decode(body.substring(0, atIdx));
    hpStr = body.substring(atIdx + 1);
  } else {
    let decoded = b64Decode(body);
    let at = decoded.lastIndexOf('@');
    if (at < 0) {
      return undefined;
    }
    methodPwd = decoded.substring(0, at);
    hpStr = decoded.substring(at + 1);
  }
  let mc = methodPwd.indexOf(':');
  s.method = mc >= 0 ? methodPwd.substring(0, mc) : methodPwd;
  s.password = mc >= 0 ? methodPwd.substring(mc + 1) : '';
  let hp = parseHostPort(hpStr);
  s.address = hp[0];
  s.port = parseInt(hp[1], 10);
  if (s.name.length === 0) {
    s.name = s.address + ':' + s.port.toString();
  }
  return s;
}

function parseHy2(link: string, scheme: string): ServerConfig | undefined {
  let parts = splitName(link, scheme.length);
  let atIdx = parts[0].lastIndexOf('@');
  if (atIdx < 0) {
    return undefined;
  }
  let s = new ServerConfig();
  s.protocol = 'hy2';
  s.password = decodeURIComponent(parts[0].substring(0, atIdx));
  let hp = parseHostPort(parts[0].substring(atIdx + 1));
  s.address = hp[0];
  s.port = parseInt(hp[1], 10);
  s.name = parts[2].length > 0 ? parts[2] : (s.address + ':' + s.port.toString());
  s.security = 'tls';
  s.sni = getParam(parts[1], 'sni');
  if (s.sni.length === 0) {
    s.sni = getParam(parts[1], 'peer');
  }
  let ins = getParam(parts[1], 'insecure');
  if (ins === '1' || ins === 'true') {
    s.insecure = true;
  }
  s.obfs = getParam(parts[1], 'obfs');
  s.obfsPassword = getParam(parts[1], 'obfs-password');
  if (s.obfsPassword.length === 0) {
    s.obfsPassword = getParam(parts[1], 'obfs-param');
  }
  s.alpn = getParam(parts[1], 'alpn');
  s.ports = getParam(parts[1], 'mport');
  if (s.ports.length === 0) {
    s.ports = getParam(parts[1], 'ports');
  }
  return s;
}

function parseTuic(link: string): ServerConfig | undefined {
  let parts = splitName(link, 'tuic://'.length);
  let atIdx = parts[0].lastIndexOf('@');
  if (atIdx < 0) {
    return undefined;
  }
  let userinfo = decodeURIComponent(parts[0].substring(0, atIdx));
  let colonIdx = userinfo.indexOf(':');
  let s = new ServerConfig();
  s.protocol = 'tuic';
  s.uuid = colonIdx >= 0 ? userinfo.substring(0, colonIdx) : userinfo;
  s.password = colonIdx >= 0 ? userinfo.substring(colonIdx + 1) : '';
  let hp = parseHostPort(parts[0].substring(atIdx + 1));
  s.address = hp[0];
  s.port = parseInt(hp[1], 10);
  s.name = parts[2].length > 0 ? parts[2] : (s.address + ':' + s.port.toString());
  s.security = 'tls';
  s.sni = getParam(parts[1], 'sni');
  if (s.sni.length === 0) {
    s.sni = getParam(parts[1], 'peer');
  }
  s.alpn = getParam(parts[1], 'alpn');
  s.congestionControl = getParam(parts[1], 'congestion_control');
  let ins = getParam(parts[1], 'allow_insecure');
  if (ins.length === 0) {
    ins = getParam(parts[1], 'insecure');
  }
  if (ins === '1' || ins === 'true') {
    s.insecure = true;
  }
  return s;
}

function parseAnytls(link: string): ServerConfig | undefined {
  let parts = splitName(link, 'anytls://'.length);
  let atIdx = parts[0].lastIndexOf('@');
  if (atIdx < 0) {
    return undefined;
  }
  let s = new ServerConfig();
  s.protocol = 'anytls';
  s.password = decodeURIComponent(parts[0].substring(0, atIdx));
  let hp = parseHostPort(parts[0].substring(atIdx + 1));
  s.address = hp[0];
  s.port = parseInt(hp[1], 10);
  s.name = parts[2].length > 0 ? parts[2] : (s.address + ':' + s.port.toString());
  s.security = getParam(parts[1], 'security');
  if (s.security !== 'reality') {
    s.security = 'tls';
  }
  s.sni = getParam(parts[1], 'sni');
  if (s.sni.length === 0) {
    s.sni = getParam(parts[1], 'peer');
  }
  s.alpn = getParam(parts[1], 'alpn');
  if (s.security === 'reality') {
    s.fp = getParam(parts[1], 'fp');
    s.pbk = getParam(parts[1], 'pbk');
    s.sid = getParam(parts[1], 'sid');
    let spx = getParam(parts[1], 'spx');
    s.spx = spx.length > 0 ? spx : '/';
  }
  let ins = getParam(parts[1], 'insecure');
  if (ins.length === 0) {
    ins = getParam(parts[1], 'allow_insecure');
  }
  if (ins === '1' || ins === 'true') {
    s.insecure = true;
  }
  return s;
}

function parsePlainProxy(link: string, schemeLen: number, protocol: string, defaultPort: number,
  forceTls: boolean): ServerConfig | undefined {
  let parts = splitName(link, schemeLen);
  let s = new ServerConfig();
  s.protocol = protocol;
  let hpStr = parts[0];
  let atIdx = parts[0].lastIndexOf('@');
  if (atIdx >= 0) {
    let userinfo = decodeURIComponent(parts[0].substring(0, atIdx));
    let colonIdx = userinfo.indexOf(':');
    s.username = colonIdx >= 0 ? userinfo.substring(0, colonIdx) : userinfo;
    s.password = colonIdx >= 0 ? userinfo.substring(colonIdx + 1) : '';
    hpStr = parts[0].substring(atIdx + 1);
  }
  let colonIdx = hpStr.lastIndexOf(':');
  if (colonIdx < 0) {
    s.address = hpStr;
    s.port = defaultPort;
  } else {
    s.address = hpStr.substring(0, colonIdx);
    s.port = parseInt(hpStr.substring(colonIdx + 1), 10);
    if (isNaN(s.port) || s.port <= 0) {
      s.port = defaultPort;
    }
  }
  s.name = parts[2].length > 0 ? parts[2] : (s.address + ':' + s.port.toString());
  s.network = 'tcp';
  if (forceTls) {
    s.security = 'tls';
  } else {
    s.security = getParam(parts[1], 'security');
    if (s.security.length === 0) {
      s.security = 'none';
    }
  }
  if (s.security === 'tls' || s.security === 'reality') {
    s.sni = getParam(parts[1], 'sni');
    if (s.sni.length === 0) {
      s.sni = getParam(parts[1], 'peer');
    }
    let ins = getParam(parts[1], 'allowInsecure');
    if (ins.length === 0) {
      ins = getParam(parts[1], 'insecure');
    }
    if (ins === '1' || ins === 'true') {
      s.insecure = true;
    }
  }
  return s.address.length > 0 ? s : undefined;
}

export function parseShareLink(link: string): ServerConfig | undefined {
  let l = link.trim();
  if (l.startsWith('vless://')) {
    return parseVless(l);
  }
  if (l.startsWith('vmess://')) {
    return parseVmess(l);
  }
  if (l.startsWith('trojan://')) {
    return parseTrojan(l);
  }
  if (l.startsWith('ss://')) {
    return parseSs(l);
  }
  if (l.startsWith('hy2://')) {
    return parseHy2(l, 'hy2://');
  }
  if (l.startsWith('hysteria2://')) {
    return parseHy2(l, 'hysteria2://');
  }
  if (l.startsWith('tuic://')) {
    return parseTuic(l);
  }
  if (l.startsWith('anytls://')) {
    return parseAnytls(l);
  }
  if (l.startsWith('http://')) {
    return parsePlainProxy(l, 'http://'.length, 'http', 80, false);
  }
  if (l.startsWith('https://')) {
    return parsePlainProxy(l, 'https://'.length, 'http', 443, true);
  }
  if (l.startsWith('socks://')) {
    return parsePlainProxy(l, 'socks://'.length, 'socks', 1080, false);
  }
  if (l.startsWith('socks5://')) {
    return parsePlainProxy(l, 'socks5://'.length, 'socks', 1080, false);
  }
  return undefined;
}

export function parseSubscription(content: string): ServerConfig[] {
  let text = content;
  if (text.indexOf('://') < 0) {
    text = b64Decode(content);
  }
  let result: ServerConfig[] = [];
  let lines = text.split('\n');
  for (let i = 0; i < lines.length; i++) {
    let s = parseShareLink(lines[i]);
    // 过滤订阅面板注入的元数据行（剩余流量/到期时间/官网），
    // 这类节点地址不可达，混入列表会导致测速全部超时（issue #14）
    if (s !== undefined && s.address !== 'subscription-info.invalid') {
      result.push(s);
    }
  }
  return result;
}
