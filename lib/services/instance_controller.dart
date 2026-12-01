import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/instance_state.dart';
import '../models/settings_models.dart';
import 'proot_channel.dart';

class InstanceController extends ChangeNotifier {
  static const int maxLogLines = 2000;

  final ProotChannel _channel = ProotChannel();
  final List<LogEntry> _logs = [];

  AppConfig _config = const AppConfig();
  EnvironmentSnapshot _snapshot = const EnvironmentSnapshot();
  EnvironmentStage _envStage = EnvironmentStage.checking;
  ServerStatus _serverStatus = ServerStatus.stopped;

  int _setupProgress = 0;
  String _setupMessage = '正在检查 PRoot 运行环境...';
  String? _lastError;
  bool _httpHealthy = false;
  bool _isUpdating = false;
  bool _isBuilding = false;
  bool _isReinstalling = false;
  bool _isCheckingUpdates = false;
  bool _isExecutingCommand = false;
  DateTime? _serverStartedAt;

  StreamSubscription<LogEntry>? _logSub;
  StreamSubscription<Map<String, dynamic>>? _stateSub;
  Timer? _healthTimer;
  Timer? _tickerTimer;

  // Callback invoked when server becomes HTTP-ready for the first time after start.
  VoidCallback? onWorkspaceReady;

  AppConfig get config => _config;
  EnvironmentSnapshot get snapshot => _snapshot;
  EnvironmentStage get envStage => _envStage;
  ServerStatus get serverStatus => _serverStatus;
  int get setupProgress => _setupProgress;
  String get setupMessage => _setupMessage;
  String? get lastError => _lastError;
  bool get httpHealthy => _httpHealthy;
  bool get isUpdating => _isUpdating;
  bool get isBuilding => _isBuilding;
  bool get isReinstalling => _isReinstalling;
  bool get isCheckingUpdates => _isCheckingUpdates;
  bool get isExecutingCommand => _isExecutingCommand;
  bool get isSupportedPlatform => _channel.isSupportedPlatform;
  bool get isRemoteMode => _config.isRemoteMode;
  List<LogEntry> get logs => List.unmodifiable(_logs);

  String get serverUrl => _config.effectiveServerUrl;

  Duration get uptime {
    if (_serverStatus != ServerStatus.running &&
        _serverStatus != ServerStatus.starting) {
      return Duration.zero;
    }
    if (_serverStartedAt != null) {
      return DateTime.now().difference(_serverStartedAt!);
    }
    return Duration(milliseconds: _snapshot.serverUptimeMs);
  }

  bool get isBootstrapping =>
      _envStage == EnvironmentStage.downloadingRootfs ||
      _envStage == EnvironmentStage.extractingRootfs ||
      _envStage == EnvironmentStage.installingNode ||
      _envStage == EnvironmentStage.installingDeps;

  Future<void> initialize() async {
    await _loadConfig();
    _attachStreams();
    await refreshStatus();

    if (_config.isRemoteMode && _config.normalizedRemoteUrl.isNotEmpty) {
      _envStage = EnvironmentStage.ready;
      _serverStatus = ServerStatus.running;
      _appendSystemLog('已启用远程实例模式: $serverUrl');
      await _checkHttpHealth();
      _startHealthMonitoring();
    } else if (_snapshot.isFullyInstalled) {
      _envStage = EnvironmentStage.ready;
      if (_snapshot.serverRunning) {
        _serverStatus = ServerStatus.running;
        _serverStartedAt = DateTime.now().subtract(
          Duration(milliseconds: _snapshot.serverUptimeMs),
        );
        _startHealthMonitoring();
        await _checkHttpHealth();
      } else if (_config.autoStart && _channel.isSupportedPlatform) {
        _appendSystemLog('检测到环境已就绪，正在自动启动 Veloce Lab 服务...');
        unawaited(startServer(autoNavigate: _config.autoOpenWorkspace));
      }
    } else {
      _envStage = EnvironmentStage.uninitialized;
    }
    notifyListeners();
  }

  void _attachStreams() {
    _logSub?.cancel();
    _logSub = _channel.logStream().listen((entry) {
      _appendLog(entry);
    });

    _stateSub?.cancel();
    _stateSub = _channel.stateStream().listen((event) {
      final type = event['type'] as String?;
      if (type == 'setup') {
        final stageStr = event['stage'] as String? ?? '';
        _setupProgress = (event['progress'] as num?)?.toInt() ?? _setupProgress;
        _setupMessage = (event['message'] as String?) ?? _setupMessage;
        _envStage = _parseStage(stageStr);
        if (_envStage == EnvironmentStage.error) {
          _lastError = _setupMessage;
        }
        notifyListeners();
      } else if (type == 'server') {
        final statusStr = event['status'] as String? ?? '';
        final message = event['message'] as String?;
        switch (statusStr) {
          case 'starting':
            _serverStatus = ServerStatus.starting;
            _httpHealthy = false;
            break;
          case 'running':
            _serverStatus = ServerStatus.running;
            _serverStartedAt = DateTime.now();
            _lastError = null;
            _startHealthMonitoring();
            break;
          case 'stopped':
            _serverStatus = ServerStatus.stopped;
            _httpHealthy = false;
            _serverStartedAt = null;
            _stopHealthMonitoring();
            break;
          case 'error':
            _serverStatus = ServerStatus.error;
            _httpHealthy = false;
            _serverStartedAt = null;
            _lastError = message ?? 'Veloce Lab 服务异常退出';
            _stopHealthMonitoring();
            break;
        }
        unawaited(refreshStatus());
        notifyListeners();
      }
    });
  }

  EnvironmentStage _parseStage(String stage) {
    switch (stage) {
      case 'downloadingRootfs':
        return EnvironmentStage.downloadingRootfs;
      case 'extractingRootfs':
        return EnvironmentStage.extractingRootfs;
      case 'installingNode':
        return EnvironmentStage.installingNode;
      case 'installingDeps':
        return EnvironmentStage.installingDeps;
      case 'ready':
        return EnvironmentStage.ready;
      case 'error':
        return EnvironmentStage.error;
      default:
        return _envStage;
    }
  }

  Future<void> refreshStatus() async {
    try {
      _snapshot = await _channel.getEnvironmentStatus();
      if (_snapshot.serverRunning && _serverStatus == ServerStatus.stopped) {
        _serverStatus = ServerStatus.running;
        _serverStartedAt ??= DateTime.now().subtract(
          Duration(milliseconds: _snapshot.serverUptimeMs),
        );
        _startHealthMonitoring();
      } else if (!_snapshot.serverRunning &&
          _serverStatus == ServerStatus.running) {
        _serverStatus = ServerStatus.stopped;
        _httpHealthy = false;
        _serverStartedAt = null;
        _stopHealthMonitoring();
      }
    } catch (e) {
      _appendSystemLog('获取环境状态失败: $e');
    }
    notifyListeners();
  }

  Future<bool> bootstrapEnvironment() async {
    _lastError = null;
    _setupProgress = 2;
    _setupMessage = '正在准备 PRoot Ubuntu 26.04 环境...';
    _envStage = EnvironmentStage.downloadingRootfs;
    _appendSystemLog('开始首次初始化 PRoot 环境与 Veloce Lab...');
    notifyListeners();

    try {
      await _channel.bootstrapEnvironment(_config);
      await refreshStatus();
      _envStage = EnvironmentStage.ready;
      _setupProgress = 100;
      _setupMessage = '环境安装完成！';
      notifyListeners();
      return true;
    } catch (e) {
      _envStage = EnvironmentStage.error;
      _lastError = e.toString();
      _setupMessage = '初始化失败: $e';
      _appendSystemLog('初始化失败: $e');
      notifyListeners();
      return false;
    }
  }

  Future<void> startServer({bool autoNavigate = false}) async {
    if (_serverStatus == ServerStatus.starting ||
        _serverStatus == ServerStatus.running) {
      return;
    }
    _lastError = null;
    _httpHealthy = false;
    _serverStatus = ServerStatus.starting;
    _appendSystemLog(
      '正在启动 Veloce Lab (端口: ${_config.port})...',
    );
    notifyListeners();

    try {
      await _channel.startServer(
        port: _config.port,
        bindSdcard: _config.bindSdcard,
        useProotCompat: _config.useProotCompat,
      );
      _startHealthMonitoring(notifyWhenReady: autoNavigate);
    } catch (e) {
      _serverStatus = ServerStatus.error;
      _lastError = e.toString();
      _appendSystemLog('启动服务失败: $e');
      notifyListeners();
    }
  }

  Future<void> stopServer() async {
    _serverStatus = ServerStatus.stopping;
    _httpHealthy = false;
    _stopHealthMonitoring();
    notifyListeners();

    try {
      await _channel.stopServer();
      await Future<void>.delayed(const Duration(milliseconds: 400));
      await refreshStatus();
      _serverStatus = ServerStatus.stopped;
      _serverStartedAt = null;
    } catch (e) {
      _lastError = e.toString();
      _appendSystemLog('停止服务失败: $e');
    }
    notifyListeners();
  }

  Future<void> restartServer({bool autoNavigate = false}) async {
    await stopServer();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await startServer(autoNavigate: autoNavigate);
  }

  Future<CommandExecResult> execCommand(String command) async {
    final trimmed = command.trim();
    if (trimmed.isEmpty) {
      return const CommandExecResult(exitCode: 0, output: '');
    }
    _isExecutingCommand = true;
    notifyListeners();
    try {
      return await _channel.execCommand(
        trimmed,
        bindSdcard: _config.bindSdcard,
        useProotCompat: _config.useProotCompat,
      );
    } finally {
      _isExecutingCommand = false;
      notifyListeners();
    }
  }

  Future<bool> updateVeloceLab() async {
    if (_isUpdating || _isBuilding) return false;
    _isUpdating = true;
    _appendSystemLog('开始更新 veloce-ailab/veloce-lab...');
    notifyListeners();
    try {
      final res = await _channel.updateVeloceLab(
        bindSdcard: _config.bindSdcard,
        useProotCompat: _config.useProotCompat,
      );
      await refreshStatus();
      return res.exitCode == 0;
    } catch (e) {
      _appendSystemLog('更新失败: $e');
      return false;
    } finally {
      _isUpdating = false;
      notifyListeners();
    }
  }

  Future<bool> buildVeloceLab() async {
    if (_isBuilding || _isUpdating) return false;
    _isBuilding = true;
    _appendSystemLog('开始按依赖顺序构建 Veloce Lab (yarn workspaces foreach -At run build)...');
    notifyListeners();
    try {
      final res = await _channel.buildVeloceLab(
        bindSdcard: _config.bindSdcard,
        useProotCompat: _config.useProotCompat,
      );
      await refreshStatus();
      return res.exitCode == 0;
    } catch (e) {
      _appendSystemLog('构建失败: $e');
      return false;
    } finally {
      _isBuilding = false;
      notifyListeners();
    }
  }

  /// Reinstalls the Veloce Lab application from the plugin manifest.
  ///
  /// [keepData] is the whole point of this entry point: the database, uploaded
  /// files and memories live under `/opt/veloce-lab/data`, and a reinstall that
  /// kept them is how a broken application is repaired without losing anything.
  Future<bool> reinstallVeloceLab({
    bool keepData = true,
    bool upgrade = false,
  }) async {
    if (_isReinstalling) return false;
    _isReinstalling = true;
    _appendSystemLog(
      keepData
          ? '开始重装 Veloce Lab 本体（保留 data 目录）...'
          : '开始重装 Veloce Lab 本体（将清空 data 目录）...',
    );
    notifyListeners();
    try {
      // The service stops asynchronously, and replacing node_modules while the
      // node process is still exiting leaves it running against deleted files.
      // Waiting for the process to actually disappear makes the reinstall
      // deterministic instead of a race with shutdown.
      if (!await _awaitServerStopped()) {
        _appendSystemLog('服务端未能在预期时间内停止，重装已取消');
        return false;
      }
      final res = await _channel.reinstallVeloce(
        port: _config.port,
        bindSdcard: _config.bindSdcard,
        useProotCompat: _config.useProotCompat,
        keepData: keepData,
        upgrade: upgrade,
      );
      await refreshStatus();
      return res.exitCode == 0;
    } catch (e) {
      _appendSystemLog('重装失败: $e');
      return false;
    } finally {
      _isReinstalling = false;
      notifyListeners();
    }
  }

  /// Polls the native side until the server process is gone. Returns false if
  /// it is still running after [timeout], so the caller can back out instead of
  /// swapping files underneath a live process.
  Future<bool> _awaitServerStopped({
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      try {
        final snapshot = await _channel.getEnvironmentStatus();
        if (!snapshot.serverRunning) {
          _snapshot = snapshot;
          return true;
        }
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
    return false;
  }

  /// Reads the published versions of [plugins], or of everything this
  /// deployment declares when the list is empty.
  Future<List<PluginUpdateInfo>> checkPluginUpdates({
    List<String> plugins = const [],
  }) async {
    if (!_channel.isSupportedPlatform) return const [];
    _isCheckingUpdates = true;
    notifyListeners();
    try {
      final raw = await _channel.checkPluginUpdates(plugins: plugins);
      return raw
          .map((json) => PluginUpdateInfo.fromJson(json))
          .where((item) => item.name.isNotEmpty)
          .toList();
    } catch (e) {
      _appendSystemLog('检查插件更新失败: $e');
      return const [];
    } finally {
      _isCheckingUpdates = false;
      notifyListeners();
    }
  }

  Future<String> readYumeriConfig() => _channel.readYumeriConfig();

  Future<void> writeYumeriConfig(String content) async {
    await _channel.writeYumeriConfig(content);
    _appendSystemLog('已保存 yumeri.json 配置');
  }

  Future<void> requestIgnoreBatteryOptimizations() async {
    await _channel.requestIgnoreBatteryOptimizations();
    await Future<void>.delayed(const Duration(seconds: 1));
    await refreshStatus();
  }

  Future<void> openNotificationSettings() async {
    await _channel.openNotificationSettings();
    await Future<void>.delayed(const Duration(seconds: 1));
    await refreshStatus();
  }

  Future<void> resetEnvironment() async {
    await stopServer();
    await _channel.resetEnvironment();
    await refreshStatus();
    _envStage = EnvironmentStage.uninitialized;
    _setupProgress = 0;
    _setupMessage = '环境已重置，请重新初始化';
    _lastError = null;
    notifyListeners();
  }

  Future<void> updateConfig(AppConfig next) async {
    final endpointChanged =
        next.effectiveServerUrl != _config.effectiveServerUrl ||
            next.connectionMode != _config.connectionMode;
    _config = next;
    await _saveConfig(next);
    if (endpointChanged) {
      _httpHealthy = false;
      if (_config.isRemoteMode && _config.normalizedRemoteUrl.isNotEmpty) {
        _envStage = EnvironmentStage.ready;
        _serverStatus = ServerStatus.running;
        await _checkHttpHealth();
        _startHealthMonitoring();
      } else {
        await refreshStatus();
        if (_snapshot.isFullyInstalled) {
          _envStage = EnvironmentStage.ready;
          if (_snapshot.serverRunning) {
            await _checkHttpHealth();
          }
        } else {
          _envStage = EnvironmentStage.uninitialized;
        }
      }
    }
    notifyListeners();
  }

  Future<(bool, String)> testRemoteConnection(String rawUrl) async {
    var url = rawUrl.trim();
    if (url.isEmpty) return (false, '请输入远程服务器地址');
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'http://$url';
    }
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    try {
      final resp = await http
          .get(Uri.parse('$url/api/auth/configuration'))
          .timeout(const Duration(seconds: 5));
      if (resp.statusCode >= 200 && resp.statusCode < 500) {
        return (true, '连接成功 (HTTP ${resp.statusCode})');
      }
      return (false, '服务器返回 HTTP ${resp.statusCode}');
    } catch (e) {
      return (false, '无法连接: $e');
    }
  }

  Future<bool> checkHealthNow() => _checkHttpHealth();

  void clearLogs() {
    _logs.clear();
    notifyListeners();
  }

  void _appendSystemLog(String message) {
    _appendLog(
      LogEntry(
        timestamp: DateTime.now(),
        stream: 'system',
        line: message,
      ),
    );
  }

  void _appendLog(LogEntry entry) {
    _logs.add(entry);
    if (_logs.length > maxLogLines) {
      _logs.removeRange(0, _logs.length - maxLogLines);
    }
    notifyListeners();
  }

  void _startHealthMonitoring({bool notifyWhenReady = false}) {
    _stopHealthMonitoring();
    var firedReadyCallback = false;

    _healthTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      final ok = await _checkHttpHealth();
      if (ok && notifyWhenReady && !firedReadyCallback) {
        firedReadyCallback = true;
        onWorkspaceReady?.call();
      }
    });

    _tickerTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_serverStatus == ServerStatus.running ||
          _serverStatus == ServerStatus.starting) {
        notifyListeners();
      }
    });
  }

  void _stopHealthMonitoring() {
    _healthTimer?.cancel();
    _healthTimer = null;
    _tickerTimer?.cancel();
    _tickerTimer = null;
  }

  Future<bool> _checkHttpHealth() async {
    try {
      final resp = await http
          .get(Uri.parse(serverUrl))
          .timeout(const Duration(seconds: 2));
      final ok = resp.statusCode >= 200 && resp.statusCode < 500;
      if (ok != _httpHealthy) {
        _httpHealthy = ok;
        if (ok) {
          _appendSystemLog('Veloce Lab HTTP 服务已就绪 ($serverUrl)');
        }
        notifyListeners();
      }
      return ok;
    } catch (_) {
      if (_httpHealthy) {
        _httpHealthy = false;
        notifyListeners();
      }
      return false;
    }
  }

  Future<void> _loadConfig() async {
    final prefs = await SharedPreferences.getInstance();
    _config = AppConfig(
      connectionMode: prefs.getString('connectionMode') ?? 'local',
      remoteUrl: prefs.getString('remoteUrl') ?? '',
      remoteApiToken: prefs.getString('remoteApiToken') ?? '',
      useChinaMirror: prefs.getBool('useChinaMirror') ?? true,
      port: prefs.getInt('port') ?? 3000,
      autoStart: prefs.getBool('autoStart') ?? true,
      autoOpenWorkspace: prefs.getBool('autoOpenWorkspace') ?? true,
      bindSdcard: prefs.getBool('bindSdcard') ?? false,
      useProotCompat: prefs.getBool('useProotCompat') ?? false,
      customRootfsUrl: prefs.getString('customRootfsUrl') ?? '',
    );
  }

  Future<void> _saveConfig(AppConfig c) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('connectionMode', c.connectionMode);
    await prefs.setString('remoteUrl', c.remoteUrl);
    await prefs.setString('remoteApiToken', c.remoteApiToken);
    await prefs.setBool('useChinaMirror', c.useChinaMirror);
    await prefs.setInt('port', c.port);
    await prefs.setBool('autoStart', c.autoStart);
    await prefs.setBool('autoOpenWorkspace', c.autoOpenWorkspace);
    await prefs.setBool('bindSdcard', c.bindSdcard);
    await prefs.setBool('useProotCompat', c.useProotCompat);
    await prefs.setString('customRootfsUrl', c.customRootfsUrl);
  }

  @override
  void dispose() {
    _stopHealthMonitoring();
    _logSub?.cancel();
    _stateSub?.cancel();
    super.dispose();
  }
}
