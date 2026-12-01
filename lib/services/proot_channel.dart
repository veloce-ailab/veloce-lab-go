import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../models/instance_state.dart';

class CommandExecResult {
  final int exitCode;
  final String output;

  const CommandExecResult({
    required this.exitCode,
    required this.output,
  });
}

class ProotChannel {
  static const MethodChannel _method = MethodChannel('com.velocelab.go/proot');
  static const EventChannel _logEvents =
      EventChannel('com.velocelab.go/proot_logs');
  static const EventChannel _stateEvents =
      EventChannel('com.velocelab.go/proot_state');
  static const EventChannel _ptyEvents =
      EventChannel('com.velocelab.go/pty_events');

  bool get isSupportedPlatform => Platform.isAndroid;

  Stream<Map<String, dynamic>> ptyEventStream() {
    if (!isSupportedPlatform) {
      return const Stream<Map<String, dynamic>>.empty();
    }
    return _ptyEvents.receiveBroadcastStream().map((event) {
      if (event is Map) {
        return Map<String, dynamic>.from(event);
      }
      return <String, dynamic>{};
    });
  }

  Stream<LogEntry> logStream() {
    if (!isSupportedPlatform) {
      return const Stream<LogEntry>.empty();
    }
    return _logEvents.receiveBroadcastStream().map((event) {
      if (event is Map) {
        return LogEntry.fromMap(event);
      }
      return LogEntry(
        timestamp: DateTime.now(),
        stream: 'stdout',
        line: event?.toString() ?? '',
      );
    });
  }

  Stream<Map<String, dynamic>> stateStream() {
    if (!isSupportedPlatform) {
      return const Stream<Map<String, dynamic>>.empty();
    }
    return _stateEvents.receiveBroadcastStream().map((event) {
      if (event is Map) {
        return Map<String, dynamic>.from(event);
      }
      return <String, dynamic>{};
    });
  }

  Future<EnvironmentSnapshot> getEnvironmentStatus() async {
    if (!isSupportedPlatform) {
      return const EnvironmentSnapshot(
        prootBinaryReady: false,
        rootfsInstalled: false,
        nodeInstalled: false,
        veloceInstalled: false,
        arch: 'non-android',
      );
    }
    final res = await _method.invokeMethod<Map<dynamic, dynamic>>(
      'getEnvironmentStatus',
    );
    return EnvironmentSnapshot.fromMap(res ?? const {});
  }

  Future<void> bootstrapEnvironment(AppConfig config) async {
    if (!isSupportedPlatform) {
      throw UnsupportedError('PRoot 原生运行环境仅支持在 Android 设备上运行');
    }
    await _method.invokeMethod<bool>(
      'bootstrapEnvironment',
      config.toBootstrapArgs(),
    );
  }

  Future<void> startServer({
    required int port,
    required bool bindSdcard,
    bool useProotCompat = false,
  }) async {
    if (!isSupportedPlatform) {
      throw UnsupportedError('容器服务仅支持在 Android 设备上启动');
    }
    await _method.invokeMethod<bool>('startServer', {
      'port': port,
      'bindSdcard': bindSdcard,
      'useProotCompat': useProotCompat,
    });
  }

  Future<void> stopServer() async {
    if (!isSupportedPlatform) return;
    await _method.invokeMethod<bool>('stopServer');
  }

  Future<CommandExecResult> execCommand(
    String command, {
    String workDir = '/opt/veloce-lab',
    bool bindSdcard = false,
    bool useProotCompat = false,
  }) async {
    if (!isSupportedPlatform) {
      return const CommandExecResult(
        exitCode: 1,
        output: '当前非 Android 平台，无法调用容器环境。',
      );
    }
    final res = await _method.invokeMethod<Map<dynamic, dynamic>>(
      'execCommand',
      {
        'command': command,
        'workDir': workDir,
        'bindSdcard': bindSdcard,
        'useProotCompat': useProotCompat,
      },
    );
    return CommandExecResult(
      exitCode: (res?['exitCode'] as num?)?.toInt() ?? -1,
      output: (res?['output'] as String?) ?? '',
    );
  }

  Future<CommandExecResult> updateVeloceLab({
    bool bindSdcard = false,
    bool useProotCompat = false,
  }) async {
    if (!isSupportedPlatform) {
      return const CommandExecResult(
        exitCode: 1,
        output: '当前非 Android 平台，无法更新 Veloce Lab。',
      );
    }
    final res = await _method.invokeMethod<Map<dynamic, dynamic>>(
      'updateVeloceLab',
      {
        'bindSdcard': bindSdcard,
        'useProotCompat': useProotCompat,
      },
    );
    return CommandExecResult(
      exitCode: (res?['exitCode'] as num?)?.toInt() ?? -1,
      output: (res?['output'] as String?) ?? '',
    );
  }

  Future<CommandExecResult> buildVeloceLab({
    bool bindSdcard = false,
    bool useProotCompat = false,
  }) async {
    if (!isSupportedPlatform) {
      return const CommandExecResult(
        exitCode: 1,
        output: '当前非 Android 平台，无法构建 Veloce Lab。',
      );
    }
    final res = await _method.invokeMethod<Map<dynamic, dynamic>>(
      'buildVeloceLab',
      {
        'bindSdcard': bindSdcard,
        'useProotCompat': useProotCompat,
      },
    );
    return CommandExecResult(
      exitCode: (res?['exitCode'] as num?)?.toInt() ?? -1,
      output: (res?['output'] as String?) ?? '',
    );
  }

  /// Reinstalls the Veloce Lab application, keeping the data directory unless
  /// [keepData] is false. The plugin set comes from yumeri.json.
  Future<CommandExecResult> reinstallVeloce({
    required int port,
    bool bindSdcard = false,
    bool useProotCompat = false,
    bool keepData = true,
    bool upgrade = false,
  }) async {
    if (!isSupportedPlatform) {
      return const CommandExecResult(
        exitCode: 1,
        output: '当前非 Android 平台，无法重装 Veloce Lab。',
      );
    }
    final res = await _method.invokeMethod<Map<dynamic, dynamic>>(
      'reinstallVeloce',
      {
        'port': port,
        'bindSdcard': bindSdcard,
        'useProotCompat': useProotCompat,
        'keepData': keepData,
        'upgrade': upgrade,
      },
    );
    return CommandExecResult(
      exitCode: (res?['exitCode'] as num?)?.toInt() ?? -1,
      output: (res?['output'] as String?) ?? '',
    );
  }

  /// Asks the registry for the published versions of [plugins]. An empty list
  /// means "whatever this deployment declares".
  Future<List<Map<String, dynamic>>> checkPluginUpdates({
    List<String> plugins = const [],
    String? registry,
  }) async {
    if (!isSupportedPlatform) return const [];
    final res = await _method.invokeMethod<List<dynamic>>(
      'checkPluginUpdates',
      {
        'plugins': plugins,
        if (registry != null && registry.isNotEmpty) 'registry': registry,
      },
    );
    return (res ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<String> readYumeriConfig() async {
    if (!isSupportedPlatform) return '';
    return (await _method.invokeMethod<String>('readYumeriConfig')) ?? '';
  }

  Future<void> writeYumeriConfig(String content) async {
    if (!isSupportedPlatform) return;
    await _method.invokeMethod<bool>('writeYumeriConfig', {
      'content': content,
    });
  }

  Future<void> resetEnvironment() async {
    if (!isSupportedPlatform) return;
    await _method.invokeMethod<bool>('resetEnvironment');
  }

  Future<void> requestIgnoreBatteryOptimizations() async {
    if (!isSupportedPlatform) return;
    await _method.invokeMethod<bool>('requestIgnoreBatteryOptimizations');
  }

  Future<void> openNotificationSettings() async {
    if (!isSupportedPlatform) return;
    await _method.invokeMethod<bool>('openNotificationSettings');
  }

  Future<void> ptyCreate({
    required String sessionId,
    required String workDir,
    required bool bindSdcard,
    required bool useProotCompat,
    required int rows,
    required int cols,
  }) async {
    if (!isSupportedPlatform) {
      throw UnsupportedError('会话终端仅支持在 Android 设备上运行');
    }
    await _method.invokeMethod<bool>('ptyCreate', {
      'sessionId': sessionId,
      'workDir': workDir,
      'bindSdcard': bindSdcard,
      'useProotCompat': useProotCompat,
      'rows': rows,
      'cols': cols,
    });
  }

  Future<void> ptyWrite(String sessionId, Uint8List data) async {
    if (!isSupportedPlatform) return;
    await _method.invokeMethod<bool>('ptyWrite', {
      'sessionId': sessionId,
      'data': data,
    });
  }

  Future<void> ptyResize(String sessionId, int rows, int cols) async {
    if (!isSupportedPlatform) return;
    await _method.invokeMethod<bool>('ptyResize', {
      'sessionId': sessionId,
      'rows': rows,
      'cols': cols,
    });
  }

  Future<void> ptyClose(String sessionId) async {
    if (!isSupportedPlatform) return;
    await _method.invokeMethod<bool>('ptyClose', {
      'sessionId': sessionId,
    });
  }
}
