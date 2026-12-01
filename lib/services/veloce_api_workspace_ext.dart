import 'dart:convert';

import '../models/workspace_tools_models.dart';
import 'veloce_api_client.dart';

/// Typed API extensions for Phase 1 & Phase 2 features:
/// Session archive/reorder/fork/tasks, Runtype (Goal/Plan), Explorer, Git,
/// Side-Ask, Timeline, Remote Connector Terminal, SSH, and Quota Monitor.
extension VeloceWorkspaceApiExt on VeloceApiClient {
  Map<String, dynamic> _map(dynamic data) =>
      data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};

  // ---- Session Archive / Reorder / Fork ----

  Future<void> archiveSession(String sessionId, bool archived) async {
    await putJson(
      '/api/user/advanced-chat/sessions/${Uri.encodeComponent(sessionId)}/archive',
      {'archived': archived},
    );
  }

  Future<void> reorderSessions(List<String> ids) async {
    await putJson('/api/user/advanced-chat/session-order', {'ids': ids});
  }

  Future<bool> checkForkEnabled() async {
    try {
      final data = _map(await getJson('/api/user/advanced-chat/fork'));
      return data['enabled'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<String> forkSession(String sessionId, String messageId) async {
    final data = _map(await postJson(
      '/api/user/advanced-chat/sessions/${Uri.encodeComponent(sessionId)}/fork',
      {'message_id': messageId},
    ));
    return (data['id'] ?? '').toString();
  }

  // ---- Session Tasks (Task Plan) ----

  Future<List<SessionTaskItem>> fetchSessionTasks(String sessionId) async {
    final data = await getJson(
      '/api/user/advanced-chat/sessions/${Uri.encodeComponent(sessionId)}/tasks',
    );
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => SessionTaskItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }

  Future<SessionTaskItem> createSessionTask(
    String sessionId, {
    required String title,
    String description = '',
    String status = 'pending',
    String note = '',
  }) async {
    final data = _map(await postJson(
      '/api/user/advanced-chat/sessions/${Uri.encodeComponent(sessionId)}/tasks',
      {
        'title': title,
        if (description.isNotEmpty) 'description': description,
        'status': status,
        if (note.isNotEmpty) 'note': note,
      },
    ));
    return SessionTaskItem.fromJson(data);
  }

  Future<SessionTaskItem> updateSessionTask(
    String sessionId,
    String taskId, {
    String? title,
    String? description,
    String? status,
    String? note,
  }) async {
    final data = _map(await putJson(
      '/api/user/advanced-chat/sessions/${Uri.encodeComponent(sessionId)}/tasks/${Uri.encodeComponent(taskId)}',
      {
        if (title != null) 'title': title,
        if (description != null) 'description': description,
        if (status != null) 'status': status,
        if (note != null) 'note': note,
      },
    ));
    return SessionTaskItem.fromJson(data);
  }

  Future<void> deleteSessionTask(String sessionId, String taskId) async {
    await deleteJson(
      '/api/user/advanced-chat/sessions/${Uri.encodeComponent(sessionId)}/tasks/${Uri.encodeComponent(taskId)}',
    );
  }

  // ---- Runtype (Goal / Plan) ----

  Future<RuntypeState> fetchRuntypeState(String sessionId) async {
    final data = _map(await getJson(
      '/api/runtype/state?session_id=${Uri.encodeComponent(sessionId)}',
    ));
    return RuntypeState.fromJson(data);
  }

  Future<RuntypeState> setRuntypeMode(String sessionId, String mode) async {
    final data = _map(await putJson('/api/runtype/mode', {
      'session_id': sessionId,
      'mode': mode,
    }));
    return RuntypeState.fromJson(data);
  }

  Future<RuntypeState> setRuntypeGoal(String sessionId, String goal) async {
    final data = _map(await putJson('/api/runtype/goal', {
      'session_id': sessionId,
      'goal': goal,
    }));
    return RuntypeState.fromJson(data);
  }

  Future<RuntypeState> updateRuntypePlan(
    String sessionId, {
    bool? clear,
    bool? approved,
    String? feedback,
    bool? deferRun,
  }) async {
    final data = _map(await putJson('/api/runtype/plan', {
      'session_id': sessionId,
      if (clear != null) 'clear': clear,
      if (approved != null) 'approved': approved,
      if (feedback != null) 'feedback': feedback,
      if (deferRun != null) 'defer_run': deferRun,
    }));
    return RuntypeState.fromJson(data);
  }

  // ---- Explorer ----

  Future<({String path, List<ExplorerEntry> entries})> fetchExplorerList({
    required String workspacePath,
    String deviceId = '',
    String path = '',
  }) async {
    final q = <String>[
      if (deviceId.isNotEmpty) 'device_id=${Uri.encodeComponent(deviceId)}',
      'workspace_path=${Uri.encodeComponent(workspacePath)}',
      if (path.isNotEmpty) 'path=${Uri.encodeComponent(path)}',
    ].join('&');
    final data = _map(await getJson('/api/explorer/list?$q'));
    final raw = data['entries'];
    final entries = raw is List
        ? raw
            .whereType<Map>()
            .map((e) => ExplorerEntry.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <ExplorerEntry>[];
    return (path: (data['path'] ?? path).toString(), entries: entries);
  }

  Future<({String path, String content})> readExplorerFile({
    required String workspacePath,
    required String path,
    String deviceId = '',
  }) async {
    final q = <String>[
      if (deviceId.isNotEmpty) 'device_id=${Uri.encodeComponent(deviceId)}',
      'workspace_path=${Uri.encodeComponent(workspacePath)}',
      'path=${Uri.encodeComponent(path)}',
    ].join('&');
    final data = _map(await getJson('/api/explorer/read?$q'));
    return (
      path: (data['path'] ?? path).toString(),
      content: (data['content'] ?? '').toString(),
    );
  }

  Future<Map<String, dynamic>> writeExplorerFile({
    required String workspacePath,
    required String path,
    required String content,
    String deviceId = '',
  }) async {
    return _map(await postJson('/api/explorer/write', {
      if (deviceId.isNotEmpty) 'device_id': deviceId,
      'workspace_path': workspacePath,
      'path': path,
      'content': content,
    }));
  }

  Future<({List<ExplorerEntry> entries, bool truncated})> searchExplorerFiles({
    required String workspacePath,
    required String query,
    String deviceId = '',
  }) async {
    final q = <String>[
      if (deviceId.isNotEmpty) 'device_id=${Uri.encodeComponent(deviceId)}',
      'workspace_path=${Uri.encodeComponent(workspacePath)}',
      'query=${Uri.encodeComponent(query)}',
    ].join('&');
    final data = _map(await getJson('/api/explorer/search?$q'));
    final raw = data['entries'];
    final entries = raw is List
        ? raw
            .whereType<Map>()
            .map((e) => ExplorerEntry.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <ExplorerEntry>[];
    return (entries: entries, truncated: data['truncated'] == true);
  }

  // ---- Git Source Control ----

  Future<GitStatusData> fetchGitStatus({
    required String deviceId,
    required String workspacePath,
    String compareBranch = '',
    String commitHash = '',
  }) async {
    final q = <String>[
      'connector_device_id=${Uri.encodeComponent(deviceId)}',
      'connector_workspace_path=${Uri.encodeComponent(workspacePath)}',
      if (compareBranch.isNotEmpty)
        'compare_branch=${Uri.encodeComponent(compareBranch)}',
      if (commitHash.isNotEmpty)
        'commit_hash=${Uri.encodeComponent(commitHash)}',
    ].join('&');
    final data = _map(await getJson('/api/user/advanced-chat/workspace/git/status?$q'));
    return GitStatusData.fromJson(data);
  }

  Future<Map<String, dynamic>> runGitAction({
    required String deviceId,
    required String workspacePath,
    required String action,
    String? path,
    String? message,
    String? approvalMode,
  }) async {
    return _map(await postJson('/api/user/advanced-chat/workspace/git/action', {
      'connector_device_id': deviceId,
      'connector_workspace_path': workspacePath,
      'action': action,
      if (path != null && path.isNotEmpty) 'path': path,
      if (message != null && message.isNotEmpty) 'message': message,
      if (approvalMode != null && approvalMode.isNotEmpty)
        'approval_mode': approvalMode,
    }));
  }

  Future<Map<String, dynamic>> fetchConnectorTask(String taskId) async {
    return _map(await getJson(
      '/api/user/advanced-chat/connector-tasks/${Uri.encodeComponent(taskId)}',
    ));
  }

  // ---- Side-Ask ----

  Future<SideAskStatusSnapshot> fetchSideAskStatus(String sessionId) async {
    final data = _map(await getJson(
      '/api/user/chat-side-ask/status?session_id=${Uri.encodeComponent(sessionId)}',
    ));
    return SideAskStatusSnapshot.fromJson(data);
  }

  Stream<({String event, Map<String, dynamic> data})> streamSideAsk({
    required String sessionId,
    required List<Map<String, String>> messages,
    String? model,
  }) {
    return streamSsePost('/api/user/chat-side-ask/ask', {
      'session_id': sessionId,
      'messages': messages,
      if (model != null && model.isNotEmpty) 'model': model,
      'stream': true,
    });
  }

  // ---- Timeline ----

  Future<SessionTimelineData> fetchSessionTimeline(String sessionId) async {
    final data = _map(await getJson(
      '/api/user/chat-timeline/sessions/${Uri.encodeComponent(sessionId)}',
    ));
    return SessionTimelineData.fromJson(data);
  }

  // ---- Remote Connector Terminal ----

  Future<Map<String, dynamic>> openRemoteTerminal({
    required String deviceId,
    String workspacePath = '',
    String shell = 'bash',
    int cols = 100,
    int rows = 30,
  }) async {
    return _map(await postJson('/api/user/advanced-chat/terminal/open', {
      'connector_device_id': deviceId,
      if (workspacePath.isNotEmpty) 'connector_workspace_path': workspacePath,
      'shell': shell,
      'cols': cols,
      'rows': rows,
    }));
  }

  Future<void> sendRemoteTerminalInput({
    required String deviceId,
    required String terminalId,
    required String text,
  }) async {
    await postJson('/api/user/advanced-chat/terminal/input', {
      'connector_device_id': deviceId,
      'terminal_id': terminalId,
      'data': base64Encode(utf8.encode(text)),
    });
  }

  Future<Map<String, dynamic>> pollRemoteTerminalOutput({
    required String deviceId,
    required String terminalId,
    required int offset,
  }) async {
    final q = 'connector_device_id=${Uri.encodeComponent(deviceId)}'
        '&terminal_id=${Uri.encodeComponent(terminalId)}'
        '&offset=$offset';
    return _map(await getJson('/api/user/advanced-chat/terminal/output?$q'));
  }

  Future<void> resizeRemoteTerminal({
    required String deviceId,
    required String terminalId,
    required int cols,
    required int rows,
  }) async {
    await postJson('/api/user/advanced-chat/terminal/resize', {
      'connector_device_id': deviceId,
      'terminal_id': terminalId,
      'cols': cols,
      'rows': rows,
    });
  }

  Future<void> closeRemoteTerminal({
    required String deviceId,
    required String terminalId,
  }) async {
    await postJson('/api/user/advanced-chat/terminal/close', {
      'connector_device_id': deviceId,
      'terminal_id': terminalId,
    });
  }

  // ---- SSH ----

  Future<List<SshConnectionItem>> fetchSshConnections() async {
    final data = _map(await getJson('/api/user/ssh/connections'));
    final raw = data['connections'];
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((e) => SshConnectionItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }

  Future<SshConnectionItem> connectSsh({
    required String host,
    int port = 22,
    required String username,
    String? password,
    String? privateKey,
    String? passphrase,
    String? label,
    String? cwd,
  }) async {
    final data = _map(await postJson('/api/user/ssh/connect', {
      'host': host,
      'port': port,
      'username': username,
      if (password != null && password.isNotEmpty) 'password': password,
      if (privateKey != null && privateKey.isNotEmpty) 'private_key': privateKey,
      if (passphrase != null && passphrase.isNotEmpty) 'passphrase': passphrase,
      if (label != null && label.isNotEmpty) 'label': label,
      if (cwd != null && cwd.isNotEmpty) 'cwd': cwd,
    }));
    return SshConnectionItem.fromJson(_map(data['connection']));
  }

  Future<Map<String, dynamic>> execSshCommand(
    String connectionId, {
    required String command,
    String? cwd,
  }) async {
    return _map(await postJson(
      '/api/user/ssh/connections/${Uri.encodeComponent(connectionId)}/exec',
      {
        'command': command,
        if (cwd != null && cwd.isNotEmpty) 'cwd': cwd,
      },
    ));
  }

  Future<void> disconnectSsh(String connectionId) async {
    await postJson(
      '/api/user/ssh/connections/${Uri.encodeComponent(connectionId)}/disconnect',
    );
  }

  // ---- Quota Monitor ----

  Future<QuotaBalancesData> fetchQuotaBalances({bool refresh = false}) async {
    final q = refresh ? '?refresh=1' : '';
    final data = _map(await getJson('/api/user/quota-monitor/balances$q'));
    return QuotaBalancesData.fromJson(data);
  }
}
