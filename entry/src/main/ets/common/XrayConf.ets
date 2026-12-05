import { ServerConfig } from '../model/ServerConfig';
import { RoutingOptions } from '../model/ProxyOptions';
import { usesSingboxKernel, buildVpnSingboxConfig, buildTestSingboxConfig, VPN_SINGBOX_PORT, TEST_SINGBOX_PORT } from './SingboxConf';

function q(s: string): string {
  let r = s.replace(/\\/g, '\\\\').replace(/"/g, '\\"');
  return '"' + r + '"';
}

export class ConfigPair {
  xrayConfig: string = '';
  singboxConfig: string = '';
}

export function buildSocksProxyOutbound(addr: string, port: number): string {
  let server = '{' + q('address') + ':' + q(addr) + ',' + q('port') + ':' + port.toString() + '}';
  return '{' + q('protocol') + ':' + q('socks') + ',' + q('settings') + ':{' + q('servers') + ':[' + server + ']}'
    + ',' + q('tag') + ':' + q('proxy') + '}';
}

function alpnArray(alpn: string): string {
  if (alpn.length === 0) {
    return '';
  }
  let items: string[] = [];
  let raw = alpn.split(',');
  for (let i = 0; i < raw.length; i++) {
    let t = raw[i].trim();
    if (t.length > 0) {
      items.push(q(t));
    }
  }
  return items.length > 0 ? ('[' + items.join(',') + ']') : '';
}

function buildStreamSettings(s: ServerConfig): string {
  let net = s.network.length > 0 ? s.network : 'tcp';
  let parts: string[] = [];
  parts.push(q('network') + ':' + q(net));

  if (net === 'ws') {
    let ws = '{';
    ws += q('path') + ':' + q(s.path.length > 0 ? s.path : '/');
    if (s.host.length > 0) {
      ws += ',' + q('headers') + ':{' + q('Host') + ':' + q(s.host) + '}';
    }
    ws += '}';
    parts.push(q('wsSettings') + ':' + ws);
  } else if (net === 'grpc') {
    parts.push(q('grpcSettings') + ':{' + q('serviceName') + ':' + q(s.path) + '}');
  } else if (net === 'httpupgrade') {
    let hu = '{' + q('path') + ':' + q(s.path.length > 0 ? s.path : '/');
    if (s.host.length > 0) {
      hu += ',' + q('host') + ':' + q(s.host);
    }
    hu += '}';
    parts.push(q('httpupgradeSettings') + ':' + hu);
  } else if (net === 'xhttp') {
    let xh = '{' + q('path') + ':' + q(s.path.length > 0 ? s.path : '/');
    if (s.host.length > 0) {
      xh += ',' + q('host') + ':' + q(s.host);
    }
    xh += '}';
    parts.push(q('xhttpSettings') + ':' + xh);
  } else if (net === 'kcp') {
    let ks = '{' + q('header') + ':{' + q('type') + ':'
      + q(s.headerType.length > 0 ? s.headerType : 'none') + '}';
    if (s.seed.length > 0) {
      ks += ',' + q('seed') + ':' + q(s.seed);
    }
    ks += '}';
    parts.push(q('kcpSettings') + ':' + ks);
  } else if (net === 'tcp') {
    if (s.headerType.length > 0 && s.headerType !== 'none') {
      parts.push(q('tcpSettings') + ':{' + q('header') + ':{' + q('type') + ':' + q(s.headerType) + '}}');
    }
  }

  let alpn = alpnArray(s.alpn);

  if (s.security === 'reality') {
    let rs = '{';
    rs += q('serverName') + ':' + q(s.sni);
    rs += ',' + q('fingerprint') + ':' + q(s.fp.length > 0 ? s.fp : 'chrome');
    rs += ',' + q('publicKey') + ':' + q(s.pbk);
    rs += ',' + q('shortId') + ':' + q(s.sid);
    rs += ',' + q('spiderX') + ':' + q(s.spx);
    if (alpn.length > 0) {
      rs += ',' + q('alpn') + ':' + alpn;
    }
    rs += '}';
    parts.push(q('security') + ':' + q('reality'));
    parts.push(q('realitySettings') + ':' + rs);
  } else if (s.security === 'tls') {
    let ts = '{';
    ts += q('serverName') + ':' + q(s.sni);
    if (s.fp.length > 0) {
      ts += ',' + q('fingerprint') + ':' + q(s.fp);
    }
    if (alpn.length > 0) {
      ts += ',' + q('alpn') + ':' + alpn;
    }
    ts += '}';
    parts.push(q('security') + ':' + q('tls'));
    parts.push(q('tlsSettings') + ':' + ts);
  }

  parts.push(q('sockopt') + ':{' + q('tcpKeepAliveIdle') + ':60,' + q('tcpKeepAliveInterval') + ':15}');

  return '{' + parts.join(',') + '}';
}

function buildHysteriaStreamSettings(s: ServerConfig): string {
  let parts: string[] = [];
  parts.push(q('network') + ':' + q('hysteria'));
  parts.push(q('security') + ':' + q('tls'));
  let ts = '{' + q('serverName') + ':' + q(s.sni)
    + ',' + q('alpn') + ':' + alpnArray(s.alpn.length > 0 ? s.alpn : 'h3') + '}';
  parts.push(q('tlsSettings') + ':' + ts);
  parts.push(q('hysteriaSettings') + ':{' + q('version') + ':2,' + q('auth') + ':' + q(s.password)
    + ',' + q('udpIdleTimeout') + ':60}');
  let masks: string[] = [];
  if (s.obfs.length > 0) {
    masks.push('{' + q('type') + ':' + q('salamander') + ',' + q('settings') + ':{'
      + q('password') + ':' + q(s.obfsPassword) + '}}');
  }
  if (s.ports.length > 0) {
    masks.push('{' + q('type') + ':' + q('udphop') + ',' + q('settings') + ':{'
      + q('mode') + ':' + q('intervallocal,intervalremote') + ',' + q('interval') + ':30,'
      + q('remotePorts') + ':' + q(s.ports) + '}}');
  }
  if (masks.length > 0) {
    parts.push(q('finalmask') + ':{' + q('udp') + ':[' + masks.join(',') + ']}');
  }
  return '{' + parts.join(',') + '}';
}

function buildProxyOutbound(s: ServerConfig): string {
  let stream = buildStreamSettings(s);
  let body = '';
  if (s.protocol === 'vless') {
    let user = '{' + q('id') + ':' + q(s.uuid) + ',' + q('encryption') + ':' + q('none');
    if (s.flow.length > 0) {
      user += ',' + q('flow') + ':' + q(s.flow);
    }
    user += '}';
    let vnext = '{' + q('address') + ':' + q(s.address) + ',' + q('port') + ':' + s.port.toString() + ',' + q('users') + ':[' + user + ']}';
    body = '{' + q('protocol') + ':' + q('vless') + ',' + q('settings') + ':{' + q('vnext') + ':[' + vnext + ']},' + q('streamSettings') + ':' + stream + '}';
  } else if (s.protocol === 'vmess') {
    let user = '{' + q('id') + ':' + q(s.uuid) + ',' + q('alterId') + ':' + s.alterId.toString()
      + ',' + q('security') + ':' + q(s.scy.length > 0 ? s.scy : 'auto') + '}';
    let vnext = '{' + q('address') + ':' + q(s.address) + ',' + q('port') + ':' + s.port.toString() + ',' + q('users') + ':[' + user + ']}';
    body = '{' + q('protocol') + ':' + q('vmess') + ',' + q('settings') + ':{' + q('vnext') + ':[' + vnext + ']},' + q('streamSettings') + ':' + stream + '}';
  } else if (s.protocol === 'trojan') {
    let server = '{' + q('address') + ':' + q(s.address) + ',' + q('port') + ':' + s.port.toString() + ',' + q('password') + ':' + q(s.password) + '}';
    body = '{' + q('protocol') + ':' + q('trojan') + ',' + q('settings') + ':{' + q('servers') + ':[' + server + ']},' + q('streamSettings') + ':' + stream + '}';
  } else if (s.protocol === 'shadowsocks') {
    let server = '{' + q('address') + ':' + q(s.address) + ',' + q('port') + ':' + s.port.toString() + ',' + q('method') + ':' + q(s.method) + ',' + q('password') + ':' + q(s.password) + '}';
    body = '{' + q('protocol') + ':' + q('shadowsocks') + ',' + q('settings') + ':{' + q('servers') + ':[' + server + ']}}';
  } else if (s.protocol === 'http' || s.protocol === 'socks') {
    let server = '{' + q('address') + ':' + q(s.address) + ',' + q('port') + ':' + s.port.toString();
    if (s.username.length > 0 || s.password.length > 0) {
      server += ',' + q('users') + ':[{' + q('user') + ':' + q(s.username) + ',' + q('pass') + ':' + q(s.password) + '}]';
    }
    server += '}';
    body = '{' + q('protocol') + ':' + q(s.protocol) + ',' + q('settings') + ':{' + q('servers') + ':[' + server + ']}'
      + ',' + q('streamSettings') + ':' + stream + '}';
  } else if (s.protocol === 'hy2') {
    let settings = '{' + q('version') + ':2,' + q('address') + ':' + q(s.address) + ','
      + q('port') + ':' + s.port.toString() + '}';
    body = '{' + q('protocol') + ':' + q('hysteria') + ',' + q('settings') + ':' + settings
      + ',' + q('streamSettings') + ':' + buildHysteriaStreamSettings(s) + '}';
  } else {
    body = '{' + q('protocol') + ':' + q('freedom') + '}';
  }
  return body.substring(0, body.length - 1) + ',' + q('tag') + ':' + q('proxy') + '}';
}

const TUN_INBOUND: string = '{"tag":"tun-in","protocol":"tun","settings":{"name":"vpn-tun","mtu":1400,"userLevel":0}'
  + ',"sniffing":{"enabled":true,"destOverride":["http","tls","quic"]}}';
const LOCAL_PROXY_INBOUND: string = '{"tag":"http-in","protocol":"http","listen":"127.0.0.1","port":10809,"settings":{"auth":"noauth"}}';
const LOCAL_SOCKS_INBOUND: string = '{"tag":"socks-in","protocol":"socks","listen":"127.0.0.1","port":10808,'
  + '"settings":{"auth":"noauth","udp":true,"ip":"127.0.0.1"}}';
const DIRECT_OUTBOUND: string = '{"protocol":"freedom","settings":{"domainStrategy":"UseIP"},"tag":"direct"}';
const BLOCK_OUTBOUND: string = '{"protocol":"blackhole","tag":"block"}';
const DNS_OUT_OUTBOUND: string = '{"protocol":"dns","tag":"dns-out"}';
const DNS_SECTION: string = '{"servers":['
  + '{"address":"https://1.1.1.1/dns-query","domains":["geosite:geolocation-!cn"],"skipFallback":true},'
  + '{"address":"https://8.8.8.8/dns-query","domains":["geosite:geolocation-!cn"],"skipFallback":true},'
  + '{"address":"223.5.5.5"}'
  + '],"queryStrategy":"UseIP"}';

function toDomainRule(raw: string): string {
  let t = raw.trim();
  if (t.length === 0) {
    return '';
  }
  if (t.startsWith('geosite:') || t.startsWith('domain:') || t.startsWith('full:')
    || t.startsWith('regexp:') || t.startsWith('keyword:') || t.startsWith('ext:')) {
    return q(t);
  }
  return q('domain:' + t);
}

function domainList(items: string[]): string {
  let out: string[] = [];
  for (let i = 0; i < items.length; i++) {
    let d = toDomainRule(items[i]);
    if (d.length > 0) {
      out.push(d);
    }
  }
  return '[' + out.join(',') + ']';
}

function buildRouting(r: RoutingOptions): string {
  let rules: string[] = [];
  rules.push('{"type":"field","inboundTag":["tun-in"],"port":53,"outboundTag":"dns-out"}');
  rules.push('{"type":"field","inboundTag":["http-in","socks-in"],"outboundTag":"proxy"}');
  rules.push('{"type":"field","ip":["223.5.5.5"],"outboundTag":"direct"}');
  rules.push('{"type":"field","ip":["geoip:private"],"outboundTag":"direct"}');
  if (r.blockAds) {
    rules.push('{"type":"field","domain":["geosite:category-ads-all"],"outboundTag":"block"}');
  }
  // 用户强制代理的域名优先级最高，必须先于 geosite:cn / geoip:cn 直连规则，
  // 否则命中 cn 的站点会被提前送进 direct（issue #13）
  if (r.proxyDomains.length > 0) {
    rules.push('{"type":"field","domain":' + domainList(r.proxyDomains) + ',"outboundTag":"proxy"}');
  }
  if (r.directDomains.length > 0) {
    rules.push('{"type":"field","domain":' + domainList(r.directDomains) + ',"outboundTag":"direct"}');
  }
  if (r.bypassCn) {
    rules.push('{"type":"field","domain":["geosite:cn"],"outboundTag":"direct"}');
    rules.push('{"type":"field","ip":["geoip:cn"],"outboundTag":"direct"}');
  }
  let strategy = r.domainStrategy.length > 0 ? r.domainStrategy : 'IPIfNonMatch';
  return '{"domainStrategy":' + q(strategy) + ',"rules":[' + rules.join(',') + ']}';
}

export function buildTestConfig(server: ServerConfig): string {
  return '{' + q('outbounds') + ':[' + buildProxyOutbound(server) + ']}';
}

export function buildTestConfigPair(server: ServerConfig, singboxListenPort: number = TEST_SINGBOX_PORT): ConfigPair {
  let pair = new ConfigPair();
  if (usesSingboxKernel(server)) {
    pair.xrayConfig = '{' + q('outbounds') + ':['
      + buildSocksProxyOutbound('127.0.0.1', singboxListenPort) + ']}';
    pair.singboxConfig = buildTestSingboxConfig(server, singboxListenPort);
  } else {
    pair.xrayConfig = buildTestConfig(server);
  }
  return pair;
}

const WEAK_LINK_POLICY: string =
  '{"levels":{"0":{"handshake":10,"connIdle":180,"uplinkOnly":3,"downlinkOnly":10}}}';

function buildVpnXrayConfig(proxyOutbound: string, logErrorPath: string, routing: RoutingOptions): string {
  let logCfg = '{' + q('loglevel') + ':' + q('error');
  if (logErrorPath.length > 0) {
    logCfg += ',' + q('error') + ':' + q(logErrorPath);
  }
  logCfg += '}';
  let outbounds = proxyOutbound + ',' + DIRECT_OUTBOUND + ',' + DNS_OUT_OUTBOUND;
  if (routing.blockAds) {
    outbounds += ',' + BLOCK_OUTBOUND;
  }
  return '{' + q('log') + ':' + logCfg
    + ',' + q('dns') + ':' + DNS_SECTION
    + ',' + q('policy') + ':' + WEAK_LINK_POLICY
    + ',' + q('inbounds') + ':[' + TUN_INBOUND + ',' + LOCAL_PROXY_INBOUND + ',' + LOCAL_SOCKS_INBOUND + ']'
    + ',' + q('outbounds') + ':[' + outbounds + ']'
    + ',' + q('routing') + ':' + buildRouting(routing)
    + '}';
}

export function buildXrayConfig(server: ServerConfig, logErrorPath: string, routing: RoutingOptions): string {
  return buildVpnXrayConfig(buildProxyOutbound(server), logErrorPath, routing);
}

export function buildVpnConfigPair(server: ServerConfig, logErrorPath: string, routing: RoutingOptions): ConfigPair {
  let pair = new ConfigPair();
  if (usesSingboxKernel(server)) {
    pair.xrayConfig = buildVpnXrayConfig(buildSocksProxyOutbound('127.0.0.1', VPN_SINGBOX_PORT),
      logErrorPath, routing);
    pair.singboxConfig = buildVpnSingboxConfig(server);
  } else {
    pair.xrayConfig = buildXrayConfig(server, logErrorPath, routing);
  }
  return pair;
}
