enum EnvironmentStage {
  checking,
  uninitialized,
  downloadingRootfs,
  extractingRootfs,
  installingNode,
  installingDeps,
  ready,
  error,
}

enum ServerStatus {
  stopped,
  starting,
  running,
  stopping,
  error,
}

class LogEntry {
  final DateTime timestamp;
  final String stream; // 'stdout' | 'stderr' | 'system'
  final String line;

  const LogEntry({
    required this.timestamp,
    required this.stream,
    required this.line,
  });

  factory LogEntry.fromMap(Map<dynamic, dynamic> map) {
    final ts = (map['timestamp'] as num?)?.toInt() ??
        DateTime.now().millisecondsSinceEpoch;
    return LogEntry(
      timestamp: DateTime.fromMillisecondsSinceEpoch(ts),
      stream: (map['stream'] as String?) ?? 'stdout',
      line: (map['line'] as String?) ?? '',
    );
  }
}

class AppConfig {
  final String connectionMode; // 'local' | 'remote'
  final String remoteUrl;
  final String remoteApiToken;
  final bool useChinaMirror;
  final String repoUrl;
  final String branch;
  final int port;
  final String runMode; // 'dev' | 'prod'
  final bool autoStart;
  final bool autoOpenWorkspace;
  final bool bindSdcard;
  final bool useProotCompat;
  final String customRootfsUrl;

  const AppConfig({
    this.connectionMode = 'local',
    this.remoteUrl = '',
    this.remoteApiToken = '',
    this.useChinaMirror = true,
    this.repoUrl = 'https://github.com/veloce-ailab/veloce-lab.git',
    this.branch = 'main',
    this.port = 3000,
    this.runMode = 'dev',
    this.autoStart = true,
    this.autoOpenWorkspace = true,
    this.bindSdcard = false,
    this.useProotCompat = false,
    this.customRootfsUrl = '',
  });

  bool get isRemoteMode => connectionMode == 'remote';

  String get normalizedRemoteUrl {
    var url = remoteUrl.trim();
    if (url.isEmpty) return '';
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'http://$url';
    }
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  String get effectiveServerUrl {
    if (isRemoteMode && normalizedRemoteUrl.isNotEmpty) {
      return normalizedRemoteUrl;
    }
    return 'http://127.0.0.1:$port';
  }

  AppConfig copyWith({
    String? connectionMode,
    String? remoteUrl,
    String? remoteApiToken,
    bool? useChinaMirror,
    String? repoUrl,
    String? branch,
    int? port,
    String? runMode,
    bool? autoStart,
    bool? autoOpenWorkspace,
    bool? bindSdcard,
    bool? useProotCompat,
    String? customRootfsUrl,
  }) {
    return AppConfig(
      connectionMode: connectionMode ?? this.connectionMode,
      remoteUrl: remoteUrl ?? this.remoteUrl,
      remoteApiToken: remoteApiToken ?? this.remoteApiToken,
      useChinaMirror: useChinaMirror ?? this.useChinaMirror,
      repoUrl: repoUrl ?? this.repoUrl,
      branch: branch ?? this.branch,
      port: port ?? this.port,
      runMode: runMode ?? this.runMode,
      autoStart: autoStart ?? this.autoStart,
      autoOpenWorkspace: autoOpenWorkspace ?? this.autoOpenWorkspace,
      bindSdcard: bindSdcard ?? this.bindSdcard,
      useProotCompat: useProotCompat ?? this.useProotCompat,
      customRootfsUrl: customRootfsUrl ?? this.customRootfsUrl,
    );
  }

  Map<String, dynamic> toBootstrapArgs() => {
        'useChinaMirror': useChinaMirror,
        'repoUrl': repoUrl,
        'branch': branch,
        'port': port,
        'runMode': runMode,
        'bindSdcard': bindSdcard,
        'useProotCompat': useProotCompat,
        if (customRootfsUrl.isNotEmpty) 'customRootfsUrl': customRootfsUrl,
      };
}

class EnvironmentSnapshot {
  final bool tawcrootBinaryReady;
  final bool prootBinaryReady;
  final String activeEngine;
  final bool rootfsInstalled;
  final bool nodeInstalled;
  final bool veloceInstalled;
  final String arch;
  final int diskUsageBytes;
  final bool serverRunning;
  final int serverPid;
  final int serverPort;
  final String serverMode;
  final int serverUptimeMs;
  final String nativeLibDir;
  final String rootfsDir;
  final bool ignoringBatteryOptimizations;
  final bool notificationsEnabled;

  const EnvironmentSnapshot({
    this.tawcrootBinaryReady = false,
    this.prootBinaryReady = false,
    this.activeEngine = 'tawcroot',
    this.rootfsInstalled = false,
    this.nodeInstalled = false,
    this.veloceInstalled = false,
    this.arch = 'arm64',
    this.diskUsageBytes = 0,
    this.serverRunning = false,
    this.serverPid = -1,
    this.serverPort = 3000,
    this.serverMode = 'dev',
    this.serverUptimeMs = 0,
    this.nativeLibDir = '',
    this.rootfsDir = '',
    this.ignoringBatteryOptimizations = false,
    this.notificationsEnabled = true,
  });

  bool get anyContainerBinaryReady => tawcrootBinaryReady || prootBinaryReady;

  bool get isFullyInstalled =>
      rootfsInstalled && nodeInstalled && veloceInstalled;

  factory EnvironmentSnapshot.fromMap(Map<dynamic, dynamic> map) {
    return EnvironmentSnapshot(
      tawcrootBinaryReady: (map['tawcrootBinaryReady'] as bool?) ?? false,
      prootBinaryReady: (map['prootBinaryReady'] as bool?) ?? false,
      activeEngine: (map['activeEngine'] as String?) ?? 'tawcroot',
      rootfsInstalled: (map['rootfsInstalled'] as bool?) ?? false,
      nodeInstalled: (map['nodeInstalled'] as bool?) ?? false,
      veloceInstalled: (map['veloceInstalled'] as bool?) ?? false,
      arch: (map['arch'] as String?) ?? 'arm64',
      diskUsageBytes: (map['diskUsageBytes'] as num?)?.toInt() ?? 0,
      serverRunning: (map['serverRunning'] as bool?) ?? false,
      serverPid: (map['serverPid'] as num?)?.toInt() ?? -1,
      serverPort: (map['serverPort'] as num?)?.toInt() ?? 3000,
      serverMode: (map['serverMode'] as String?) ?? 'dev',
      serverUptimeMs: (map['serverUptimeMs'] as num?)?.toInt() ?? 0,
      nativeLibDir: (map['nativeLibDir'] as String?) ?? '',
      rootfsDir: (map['rootfsDir'] as String?) ?? '',
      ignoringBatteryOptimizations:
          (map['ignoringBatteryOptimizations'] as bool?) ?? false,
      notificationsEnabled: (map['notificationsEnabled'] as bool?) ?? true,
    );
  }
}

String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB'];
  double size = bytes.toDouble();
  int unitIdx = 0;
  while (size >= 1024 && unitIdx < units.length - 1) {
    size /= 1024;
    unitIdx++;
  }
  return '${size.toStringAsFixed(unitIdx == 0 ? 0 : 1)} ${units[unitIdx]}';
}

String formatDuration(Duration d) {
  final hours = d.inHours;
  final minutes = d.inMinutes.remainder(60);
  final seconds = d.inSeconds.remainder(60);
  if (hours > 0) {
    return '${hours}h ${minutes}m ${seconds}s';
  }
  if (minutes > 0) {
    return '${minutes}m ${seconds}s';
  }
  return '${seconds}s';
}
