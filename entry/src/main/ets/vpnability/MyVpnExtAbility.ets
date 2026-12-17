import { VpnExtensionAbility, vpnExtension } from '@kit.NetworkKit';
import { Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { buffer } from '@kit.ArkTS';
import testNapi from 'libentry.so';

const SELF_BUNDLE: string = 'com.xii.v2rayh';
const LOG_ROTATE_MAX: number = 262144;
const LOG_ROTATE_KEEP: number = 65536;

class PerAppFile {
  mode: string = 'all';
  bundles: string[] = [];
}

export default class MyVpnExtAbility extends VpnExtensionAbility {
  private vpnConnection: vpnExtension.VpnConnection | undefined = undefined;
  private logFile: string = '';
  private configFile: string = '';
  private singboxConfigFile: string = '';
  private heartbeatTimerId: number = -1;
  private started: boolean = false;
  private createAttempts: number = 0;

  private log(msg: string): void {
    console.info('MyVpnExtAbility: ' + msg);
    if (this.logFile.length > 0) {
      try {
        let f = fs.openSync(this.logFile, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.APPEND);
        fs.writeSync(f.fd, msg + '\n');
        fs.closeSync(f);
      } catch (e) {
        console.error('log write failed: ' + JSON.stringify(e));
      }
    }
  }

  private readConfigFile(path: string): string {
    try {
      if (!fs.accessSync(path)) {
        return '';
      }
      let stat = fs.statSync(path);
      if (stat.size === 0) {
        return '';
      }
      let f = fs.openSync(path, fs.OpenMode.READ_ONLY);
      let buf = new ArrayBuffer(stat.size);
      fs.readSync(f.fd, buf);
      fs.closeSync(f);
      return buffer.from(buf).toString('utf-8');
    } catch (e) {
      this.log('readConfigFile failed: ' + JSON.stringify(e));
      return '';
    }
  }

  private readConfig(): string {
    return this.readConfigFile(this.configFile);
  }

  private rotateLog(): void {
    if (this.logFile.length === 0) {
      return;
    }
    try {
      if (!fs.accessSync(this.logFile)) {
        return;
      }
      let size: number = fs.statSync(this.logFile).size;
      if (size <= LOG_ROTATE_MAX) {
        return;
      }
      let keep: number = LOG_ROTATE_KEEP;
      let start: number = size - keep;
      if (start < 0) {
        start = 0;
        keep = size;
      }
      let f = fs.openSync(this.logFile, fs.OpenMode.READ_ONLY);
      let buf = new ArrayBuffer(keep);
      let n: number = fs.readSync(f.fd, buf, { offset: start });
      fs.closeSync(f);
      let out = fs.openSync(this.logFile, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      fs.writeSync(out.fd, '=== 日志过大，已自动截断 ===\n');
      if (n > 0) {
        fs.writeSync(out.fd, buffer.from(buf.slice(0, n)).toString('utf-8'));
      }
      fs.closeSync(out);
    } catch (e) {
      console.error('rotateLog failed: ' + JSON.stringify(e));
    }
  }

  onCreate(want: Want): void {
    try {
      this.logFile = this.context.filesDir + '/vpn.log';
      this.configFile = this.context.filesDir + '/xray_config.json';
      this.singboxConfigFile = this.context.filesDir + '/singbox_config.json';
    } catch (e) {
      this.logFile = '';
    }
    this.rotateLog();
    this.log('=== onCreate ===');
    this.setupVpn();
  }

  onRequest(want: Want, startId: number): void {
    // 进程被系统保留后再次 start 时不会走 onCreate，这里必须重建隧道
    if (this.started) {
      return;
    }
    this.log('=== onRequest ===');
    this.setupVpn();
  }

  onDestroy(): void {
    this.log('=== onDestroy ===');
    this.started = false;
    this.createAttempts = 0;
    this.stopHeartbeat();
    testNapi.stopVpn();
    testNapi.stopSingbox();
    if (this.vpnConnection) {
      this.vpnConnection.destroy().then(() => {
        this.log('vpn destroy success');
      }).catch((err: Error) => {
        this.log('vpn destroy failed: ' + JSON.stringify(err));
      });
    }
  }

  private readPerApp(): PerAppFile {
    let p = new PerAppFile();
    try {
      let path = this.context.filesDir + '/perapp.json';
      if (fs.accessSync(path)) {
        let stat = fs.statSync(path);
        if (stat.size > 0) {
          let f = fs.openSync(path, fs.OpenMode.READ_ONLY);
          let buf = new ArrayBuffer(stat.size);
          fs.readSync(f.fd, buf);
          fs.closeSync(f);
          let parsed = JSON.parse(buffer.from(buf).toString('utf-8')) as PerAppFile;
          p.mode = parsed.mode !== undefined ? parsed.mode : 'all';
          p.bundles = parsed.bundles !== undefined ? parsed.bundles : [];
        }
      }
    } catch (e) {
      this.log('readPerApp failed: ' + JSON.stringify(e));
    }
    return p;
  }

  private setupVpn(): void {
    if (this.started) {
      return;
    }
    let xrayConfig = this.readConfig();
    this.log('xray config length=' + xrayConfig.length.toString());
    if (xrayConfig.length === 0) {
      this.log('no xray config, abort');
      return;
    }
    this.started = true;
    let singboxConfig = this.readConfigFile(this.singboxConfigFile);
    this.log('singbox config length=' + singboxConfig.length.toString());

    this.vpnConnection = vpnExtension.createVpnConnection(this.context);
    this.log('connection created');

    try {
      let p1 = this.context.filesDir + '/xray_error.log';
      try { fs.unlinkSync(p1); } catch (e) {}
      let f1 = fs.openSync(p1, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE);
      fs.closeSync(f1);
    } catch (e) {
      this.log('pre-create log failed: ' + JSON.stringify(e));
    }

    let config: vpnExtension.VpnConfig = {
      addresses: [
        {
          address: { address: '10.0.0.5', family: 1 },
          prefixLength: 24
        },
        {
          address: { address: 'fd00::5', family: 2 },
          prefixLength: 64
        }
      ],
      routes: [
        {
          interface: 'vpn-tun',
          destination: {
            address: { address: '0.0.0.0', family: 1 },
            prefixLength: 0
          },
          gateway: { address: '', family: 1 },
          hasGateway: false,
          isDefaultRoute: true
        },
        {
          interface: 'vpn-tun',
          destination: {
            address: { address: '::', family: 2 },
            prefixLength: 0
          },
          gateway: { address: '', family: 2 },
          hasGateway: false,
          isDefaultRoute: true
        }
      ],
      dnsAddresses: ['8.8.8.8', '8.8.4.4', '2001:4860:4860::8888'],
      mtu: 1400,
      isIPv4Accepted: true,
      isIPv6Accepted: true
    };

    let perApp = this.readPerApp();
    let bundles: string[] = [];
    for (let i = 0; i < perApp.bundles.length; i++) {
      let b = perApp.bundles[i];
      if (b !== SELF_BUNDLE && bundles.indexOf(b) < 0) {
        bundles.push(b);
      }
    }
    if (perApp.mode === 'trust' && bundles.length > 0) {
      config.trustedApplications = bundles;
      this.log('per-app trust mode, apps=' + bundles.length.toString());
    } else {
      let blocked: string[] = [SELF_BUNDLE];
      if (perApp.mode === 'block') {
        for (let i = 0; i < bundles.length; i++) {
          blocked.push(bundles[i]);
        }
      }
      config.blockedApplications = blocked;
      this.log('per-app block mode, blocked=' + blocked.length.toString());
    }

    this.log('calling create(config)');
    this.vpnConnection.create(config).then((fd: number) => {
      this.createAttempts = 0;
      this.log('vpn create success, fd=' + fd.toString());
      let conn = this.vpnConnection;
      if (conn) {
        if (conn.protectProcessNet !== undefined) {
          conn.protectProcessNet().then(() => {
            this.startKernel(fd, xrayConfig, singboxConfig);
          }).catch((err: Error) => {
            this.log('protectProcessNet failed: ' + JSON.stringify(err));
            this.startKernel(fd, xrayConfig, singboxConfig);
          });
        } else {
          this.startKernel(fd, xrayConfig, singboxConfig);
        }
      }
    }).catch((err: BusinessError) => {
      this.log('vpn create failed: ' + JSON.stringify(err));
      this.createAttempts++;
      if (this.createAttempts <= 1) {
        // 旧 VPN 尚未销毁会返回 2203002，稍后重建一次
        setTimeout(() => {
          this.started = false;
          this.setupVpn();
        }, 1000);
        return;
      }
      this.started = false;
      this.createAttempts = 0;
      this.writeFatalError('VPN 创建失败: ' + JSON.stringify(err));
      this.abortVpnStart();
    });
  }

  private startHeartbeat(): void {
    this.stopHeartbeat();
    this.writeHeartbeat();
    this.heartbeatTimerId = setInterval(() => {
      this.writeHeartbeat();
    }, 5000);
  }

  private writeHeartbeat(): void {
    try {
      let path = this.context.filesDir + '/heartbeat.txt';
      let f = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      fs.writeSync(f.fd, Date.now().toString());
      fs.closeSync(f);
    } catch (e) {
      console.error('write heartbeat failed: ' + JSON.stringify(e));
    }
  }

  private stopHeartbeat(): void {
    if (this.heartbeatTimerId >= 0) {
      clearInterval(this.heartbeatTimerId);
      this.heartbeatTimerId = -1;
    }
    try {
      let path = this.context.filesDir + '/heartbeat.txt';
      if (fs.accessSync(path)) {
        fs.unlinkSync(path);
      }
    } catch (e) {
      console.error('remove heartbeat failed: ' + JSON.stringify(e));
    }
  }

  private startKernel(fd: number, xrayConfig: string, singboxConfig: string): void {
    if (singboxConfig.length > 0) {
      let sbCode: number = testNapi.startSingbox(singboxConfig);
      this.log('startSingbox code=' + sbCode.toString() + ' sbErr=' + testNapi.getSingboxError());
      if (sbCode !== 0) {
        this.log('sing-box start failed, abort vpn start');
        this.writeFatalError('sing-box 内核启动失败: ' + testNapi.getSingboxError());
        this.abortVpnStart();
        return;
      }
    }
    let code: number = testNapi.startVpnTun(fd, xrayConfig, this.context.filesDir + '/geo');
    this.log('startVpnTun code=' + code.toString() + ' lastErr=' + testNapi.getLastError());
    if (code === 0) {
      this.startHeartbeat();
    } else {
      this.writeFatalError('xray 内核启动失败: ' + testNapi.getLastError());
      this.abortVpnStart();
    }
  }

  private writeFatalError(msg: string): void {
    try {
      let path = this.context.filesDir + '/vpn_fatal.txt';
      let f = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      fs.writeSync(f.fd, msg);
      fs.closeSync(f);
    } catch (e) {
      console.error('write fatal error failed: ' + JSON.stringify(e));
    }
  }

  private abortVpnStart(): void {
    // 内核启动失败时立即销毁 TUN，避免系统流量长期被黑洞
    if (this.vpnConnection) {
      this.log('kernel start failed, destroying tun');
      this.vpnConnection.destroy().then(() => {
        this.log('vpn destroy success');
      }).catch((err: Error) => {
        this.log('vpn destroy failed: ' + JSON.stringify(err));
      });
    }
  }
}
