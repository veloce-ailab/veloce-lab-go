import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/chat_models.dart';
import 'instance_controller.dart';
import 'veloce_api_client.dart';

enum SessionSortMode {
  updatedDesc,
  createdDesc,
  titleAsc,
}

class ChatController extends ChangeNotifier {
  static const String defaultWorkspacePath = '/root/workspace';

  final InstanceController instanceController;
  late final VeloceApiClient _api;

  List<ChannelCatalogItem> _catalog = const [];
  List<WorkspaceItem> _workspaces = const [];
  List<ChatSessionItem> _sessions = const [];
  List<AgentItem> _agents = const [];
  List<NamedResourceItem> _skills = const [];
  List<NamedResourceItem> _mcpServers = const [];
  List<NamedResourceItem> _knowledgeBases = const [];
  List<ConnectorDeviceItem> _devices = const [];

  String _selectedWorkspaceId = ''; // '' means all workspaces
  SessionSortMode _sortMode = SessionSortMode.updatedDesc;
  ChatSessionItem? _activeSession;
  SessionUsageInfo _usage = const SessionUsageInfo();

  int? _selectedChannelId;
  String _selectedModel = '';

  final List<UploadedFileItem> _pendingAttachments = [];
  bool _isUploadingFile = false;

  bool _isLoadingData = false;
  bool _isLoadingSession = false;
  bool _isStreaming = false;
  bool _authRequired = false;
  bool _hasInitialSynced = false;

  String _activeRunId = '';
  String _streamingContent = '';
  String _streamingReasoning = '';
  String _streamingStatus = '';
  final List<String> _streamingTools = [];
  final List<OperationRecordItem> _streamingOperations = [];
  final List<TimelineSegment> _streamingTimeline = [];
  List<PendingApprovalTask> _pendingApprovals = const [];
  final Set<String> _decidingApprovalIds = {};
  String? _errorMessage;

  StreamSubscription<ChatStreamEvent>? _streamSub;
  Timer? _approvalPollTimer;
  Timer? _autoRefreshTimer;

  /// [apiOverride] exists for tests and previews: the settings surfaces are
  /// driven through this client, so handing in a stub keeps them off the
  /// network without changing how the app wires itself.
  ChatController({required this.instanceController, VeloceApiClient? api})
      : _api = api ??
            VeloceApiClient(
              baseUrl: instanceController.serverUrl,
              bearerToken: instanceController.config.remoteApiToken,
            ) {
    instanceController.addListener(_onInstanceChanged);
    _startAutoRefreshLoop();
  }

  VeloceApiClient get api => _api;

  List<ChannelCatalogItem> get catalog => _catalog;
  List<WorkspaceItem> get workspaces => _workspaces;
  List<ChatSessionItem> get sessions => _sessions;
  List<AgentItem> get agents => _agents;
  List<NamedResourceItem> get skills => _skills;
  List<NamedResourceItem> get mcpServers => _mcpServers;
  List<NamedResourceItem> get knowledgeBases => _knowledgeBases;
  List<ConnectorDeviceItem> get devices => _devices;

  String get defaultDeviceId {
    for (final d in _devices) {
      if (d.online) return d.id;
    }
    return _devices.isNotEmpty ? _devices.first.id : '';
  }

  String get effectiveDeviceId {
    if (_activeSession != null &&
        _activeSession!.connectorDeviceId.isNotEmpty) {
      return _activeSession!.connectorDeviceId;
    }
    if (selectedWorkspace != null && selectedWorkspace!.deviceId.isNotEmpty) {
      return selectedWorkspace!.deviceId;
    }
    return defaultDeviceId;
  }

  String get selectedWorkspaceId => _selectedWorkspaceId;
  SessionSortMode get sortMode => _sortMode;
  ChatSessionItem? get activeSession => _activeSession;

  void setSortMode(SessionSortMode mode) {
    if (_sortMode == mode) return;
    _sortMode = mode;
    notifyListeners();
  }
  SessionUsageInfo get usage => _usage;

  int? get selectedChannelId => _selectedChannelId;
  String get selectedModel => _selectedModel;

  List<UploadedFileItem> get pendingAttachments =>
      List.unmodifiable(_pendingAttachments);
  bool get isUploadingFile => _isUploadingFile;

  bool get isLoadingData => _isLoadingData;
  bool get isLoadingSession => _isLoadingSession;
  bool get isStreaming => _isStreaming;
  bool get isRunActive =>
      _isStreaming || (_activeSession?.hasRunningBackendRun ?? false);
  bool get authRequired => _authRequired;
  String get streamingContent => _streamingContent;
  String get streamingReasoning => _streamingReasoning;
  String get streamingStatus => _streamingStatus;
  List<String> get streamingTools => List.unmodifiable(_streamingTools);
  List<OperationRecordItem> get streamingOperations =>
      List.unmodifiable(_streamingOperations);
  List<TimelineSegment> get streamingTimeline =>
      List.unmodifiable(_streamingTimeline);
  List<PendingApprovalTask> get pendingApprovals => _pendingApprovals;
  bool isDecidingApproval(String taskId) =>
      _decidingApprovalIds.contains(taskId);
  String? get errorMessage => _errorMessage;

  WorkspaceItem? get selectedWorkspace {
    if (_selectedWorkspaceId.isEmpty) return null;
    for (final w in _workspaces) {
      if (w.id == _selectedWorkspaceId) return w;
    }
    return null;
  }

  String get effectiveWorkspacePath =>
      selectedWorkspace?.path.isNotEmpty == true
          ? selectedWorkspace!.path
          : defaultWorkspacePath;

  ChannelCatalogItem? get selectedChannel {
    if (_selectedChannelId == null) return null;
    for (final c in _catalog) {
      if (c.id == _selectedChannelId) return c;
    }
    return null;
  }

  List<String> get availableModelsForSelectedChannel {
    final ch = selectedChannel;
    if (ch != null) return ch.models;
    final set = <String>{};
    for (final c in _catalog) {
      set.addAll(c.models);
    }
    return set.toList()..sort();
  }

  List<ChatSessionItem> get filteredSessions {
    final base = _selectedWorkspaceId.isEmpty
        ? List<ChatSessionItem>.from(_sessions)
        : _sessions
            .where((s) =>
                s.workspaceId == _selectedWorkspaceId ||
                (s.workspaceId.isEmpty &&
                    selectedWorkspace?.path == defaultWorkspacePath))
            .toList();

    base.sort((a, b) {
      switch (_sortMode) {
        case SessionSortMode.updatedDesc:
          return b.updatedAt.compareTo(a.updatedAt);
        case SessionSortMode.createdDesc:
          return b.createdAt.compareTo(a.createdAt);
        case SessionSortMode.titleAsc:
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
      }
    });
    return base;
  }

  void _onInstanceChanged() {
    final nextUrl = instanceController.serverUrl;
    final nextToken = instanceController.config.isRemoteMode
        ? instanceController.config.remoteApiToken
        : '';
    if (_api.baseUrl != nextUrl || _api.bearerToken != nextToken) {
      _api.baseUrl = nextUrl;
      _api.bearerToken = nextToken;
      _api.setCookieHeader(null);
      _activeSession = null;
      _sessions = const [];
      _workspaces = const [];
      _catalog = const [];
      _selectedWorkspaceId = '';
      _hasInitialSynced = false;
      notifyListeners();
    }
    if (instanceController.httpHealthy &&
        !_hasInitialSynced &&
        !_isLoadingData) {
      _hasInitialSynced = true;
      unawaited(syncAll());
    }
    if (!instanceController.httpHealthy) {
      _hasInitialSynced = false;
    }
  }

  Future<void> _restoreSavedCookie() async {
    if (_api.hasSessionCookie) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('cookie_${_api.baseUrl}');
      if (saved != null && saved.isNotEmpty) {
        _api.setCookieHeader(saved);
      }
    } catch (_) {}
  }

  Future<void> _persistCookie() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cookie = _api.cookieHeader;
      if (cookie != null && cookie.isNotEmpty) {
        await prefs.setString('cookie_${_api.baseUrl}', cookie);
      }
    } catch (_) {}
  }

  Future<bool> login(String username, String password) async {
    try {
      final ok = await _api.login(username, password);
      if (ok) {
        await _persistCookie();
        _authRequired = false;
        _errorMessage = null;
        notifyListeners();
        await syncAll();
      }
      return ok;
    } catch (e) {
      _errorMessage = '登录失败: $e';
      notifyListeners();
      return false;
    }
  }

  /// Drops the local session after a sign-out: the cookie is cached per server
  /// URL, so it has to be removed here as well as on the server.
  Future<void> onLoggedOut() async {
    _api.setCookieHeader(null);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('cookie_${_api.baseUrl}');
    } catch (_) {}
    _authRequired = true;
    _activeSession = null;
    _sessions = const [];
    _workspaces = const [];
    _catalog = const [];
    _agents = const [];
    _skills = const [];
    _mcpServers = const [];
    _knowledgeBases = const [];
    _devices = const [];
    _hasInitialSynced = false;
    _errorMessage = null;
    notifyListeners();
  }

  Future<void> syncAll() async {
    if (!instanceController.httpHealthy) return;
    _isLoadingData = true;
    _errorMessage = null;
    notifyListeners();

    await _restoreSavedCookie();

    try {
      final results = await Future.wait([
        _api.fetchCatalog().catchError((Object e) {
          if (e is VeloceAuthRequiredException) throw e;
          return <ChannelCatalogItem>[];
        }),
        _api.fetchWorkspaces().catchError((Object e) {
          if (e is VeloceAuthRequiredException) throw e;
          return <WorkspaceItem>[];
        }),
        _api.fetchSessions().catchError((Object e) {
          if (e is VeloceAuthRequiredException) throw e;
          return <ChatSessionItem>[];
        }),
        _api.fetchAgents().catchError((Object _) => <AgentItem>[]),
        _api.fetchSkills().catchError((Object _) => <NamedResourceItem>[]),
        _api.fetchMcpServers().catchError((Object _) => <NamedResourceItem>[]),
        _api.fetchKnowledgeBases().catchError((Object _) => <NamedResourceItem>[]),
        _api.fetchDevices().catchError((Object _) => <ConnectorDeviceItem>[]),
      ]);

      _catalog = results[0] as List<ChannelCatalogItem>;
      _workspaces = results[1] as List<WorkspaceItem>;
      _sessions = results[2] as List<ChatSessionItem>;
      _agents = results[3] as List<AgentItem>;
      _skills = results[4] as List<NamedResourceItem>;
      _mcpServers = results[5] as List<NamedResourceItem>;
      _knowledgeBases = results[6] as List<NamedResourceItem>;
      _devices = results[7] as List<ConnectorDeviceItem>;
      _authRequired = false;

      // Ensure default /root/workspace exists on first run (bound to local device)
      if (_workspaces.isEmpty) {
        try {
          final created = await _api.createWorkspace(
            name: '默认工作区',
            path: defaultWorkspacePath,
            location: 'device',
            deviceId: defaultDeviceId,
          );
          _workspaces = [created];
        } catch (_) {
          // Fallback local representation if workspace plugin isn't enabled
          _workspaces = const [
            WorkspaceItem(
              id: '',
              name: '默认工作区',
              path: defaultWorkspacePath,
            ),
          ];
        }
      }

      if (_selectedWorkspaceId.isEmpty && _workspaces.isNotEmpty) {
        final defaultWs = _workspaces.firstWhere(
          (w) => w.path == defaultWorkspacePath,
          orElse: () => _workspaces.first,
        );
        _selectedWorkspaceId = defaultWs.id;
      }

      // Initialize default channel & model if unset
      if (_catalog.isNotEmpty) {
        final hasChannel = _selectedChannelId != null &&
            _catalog.any((c) => c.id == _selectedChannelId);
        if (!hasChannel) {
          final firstWithModels = _catalog.firstWhere(
            (c) => c.models.isNotEmpty,
            orElse: () => _catalog.first,
          );
          _selectedChannelId = firstWithModels.id;
          if (_selectedModel.isEmpty && firstWithModels.models.isNotEmpty) {
            _selectedModel = firstWithModels.models.first;
          }
        } else if (_selectedModel.isEmpty) {
          final models = availableModelsForSelectedChannel;
          if (models.isNotEmpty) _selectedModel = models.first;
        }
      }

      // Auto-select latest session if none active
      if (_activeSession == null && filteredSessions.isNotEmpty) {
        await selectSession(filteredSessions.first.id);
      } else if (_activeSession != null) {
        await refreshActiveSession();
      }
    } on VeloceAuthRequiredException {
      _authRequired = true;
      _errorMessage = '该实例启用了登录认证，请先登录';
    } catch (e) {
      _errorMessage = '同步数据失败: $e';
    } finally {
      _isLoadingData = false;
      notifyListeners();
    }
  }

  void selectWorkspace(String workspaceId) {
    _selectedWorkspaceId = workspaceId;
    notifyListeners();
  }

  Future<WorkspaceItem?> createWorkspace(String name, String path) async {
    try {
      final ws = await _api.createWorkspace(
        name: name.trim().isEmpty ? 'Workspace' : name.trim(),
        path: path.trim().isEmpty ? defaultWorkspacePath : path.trim(),
      );
      _workspaces = [..._workspaces, ws];
      _selectedWorkspaceId = ws.id;
      notifyListeners();
      return ws;
    } catch (e) {
      _errorMessage = '创建工作区失败: $e';
      notifyListeners();
      return null;
    }
  }

  Future<void> deleteWorkspace(String workspaceId) async {
    try {
      await _api.deleteWorkspace(workspaceId);
      _workspaces = _workspaces.where((w) => w.id != workspaceId).toList();
      if (_selectedWorkspaceId == workspaceId) {
        _selectedWorkspaceId =
            _workspaces.isNotEmpty ? _workspaces.first.id : '';
      }
      await syncAll();
    } catch (e) {
      _errorMessage = '删除工作区失败: $e';
      notifyListeners();
    }
  }

  Future<void> selectSession(String sessionId) async {
    _isLoadingSession = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final detail = await _api.getSession(sessionId);
      _activeSession = detail;
      if (detail.userChannelId != null && detail.userChannelId! > 0) {
        _selectedChannelId = detail.userChannelId;
      }
      if (detail.modelName.isNotEmpty) {
        _selectedModel = detail.modelName;
      }
      _usage = await _api
          .fetchSessionUsage(sessionId)
          .catchError((_) => const SessionUsageInfo());
      if (detail.latestRunId.isNotEmpty) {
        _pendingApprovals = await _api
            .fetchPendingApprovals(detail.latestRunId)
            .catchError((_) => const <PendingApprovalTask>[]);
      } else {
        _pendingApprovals = const [];
      }
    } catch (e) {
      _errorMessage = '加载会话失败: $e';
    } finally {
      _isLoadingSession = false;
      notifyListeners();
    }
  }

  Future<void> refreshActiveSession() async {
    final id = _activeSession?.id;
    if (id == null || id.isEmpty) return;
    try {
      final detail = await _api.getSession(id);
      _activeSession = detail;
      _usage = await _api
          .fetchSessionUsage(id)
          .catchError((_) => const SessionUsageInfo());
      final sessions = await _api.fetchSessions().catchError((_) => _sessions);
      _sessions = sessions;
      final runIdToCheck =
          _activeRunId.isNotEmpty ? _activeRunId : detail.latestRunId;
      if (runIdToCheck.isNotEmpty) {
        _pendingApprovals = await _api
            .fetchPendingApprovals(runIdToCheck)
            .catchError((_) => _pendingApprovals);
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<ChatSessionItem?> createNewSession({String? title}) async {
    try {
      final created = await _api.createSession(
        title: title ?? '新会话',
        modelName: _selectedModel,
        userChannelId: _selectedChannelId,
        workspaceId: _selectedWorkspaceId,
        workspacePath: effectiveWorkspacePath,
      );
      _sessions = [created, ..._sessions];
      _activeSession = created;
      _usage = const SessionUsageInfo();
      _pendingAttachments.clear();
      notifyListeners();
      return created;
    } catch (e) {
      _errorMessage = '创建会话失败: $e';
      notifyListeners();
      return null;
    }
  }

  Future<void> deleteSession(String sessionId) async {
    try {
      await _api.deleteSession(sessionId);
      _sessions = _sessions.where((s) => s.id != sessionId).toList();
      if (_activeSession?.id == sessionId) {
        _activeSession = null;
        _usage = const SessionUsageInfo();
        if (filteredSessions.isNotEmpty) {
          await selectSession(filteredSessions.first.id);
        }
      }
      notifyListeners();
    } catch (e) {
      _errorMessage = '删除会话失败: $e';
      notifyListeners();
    }
  }

  Future<void> clearActiveSessionMessages() async {
    final id = _activeSession?.id;
    if (id == null) return;
    try {
      await _api.clearSessionMessages(id);
      _activeSession = _activeSession!.copyWith(messages: const []);
      _usage = const SessionUsageInfo();
      notifyListeners();
    } catch (e) {
      _errorMessage = '清空消息失败: $e';
      notifyListeners();
    }
  }

  Future<bool> compactActiveSession() async {
    final id = _activeSession?.id;
    if (id == null) return false;
    try {
      await _api.compactSession(id);
      await refreshActiveSession();
      return true;
    } catch (e) {
      _errorMessage = '压缩上下文失败: $e';
      notifyListeners();
      return false;
    }
  }

  Future<void> regenerateActiveTitle() async {
    final id = _activeSession?.id;
    if (id == null) return;
    try {
      final title = await _api.regenerateTitle(id);
      if (title != null && title.trim().isNotEmpty && _activeSession != null) {
        _activeSession = _activeSession!.copyWith(title: title.trim());
        _sessions = _sessions
            .map((s) => s.id == id ? s.copyWith(title: title.trim()) : s)
            .toList();
        notifyListeners();
      }
    } catch (e) {
      _errorMessage = '重生成标题失败: $e';
      notifyListeners();
    }
  }

  Future<void> updateActiveSessionSettings(ChatSessionItem updated) async {
    try {
      final saved = await _api.saveSessionSnapshot(updated);
      _activeSession = saved.copyWith(messages: _activeSession?.messages);
      _sessions = _sessions
          .map((s) => s.id == saved.id ? saved : s)
          .toList();
      notifyListeners();
    } catch (e) {
      _errorMessage = '保存会话设置失败: $e';
      notifyListeners();
    }
  }

  Future<void> bindActiveSessionWorkspace(String workspaceId) async {
    final id = _activeSession?.id;
    if (id == null) return;
    try {
      final saved = await _api.bindSessionWorkspace(id, workspaceId);
      _activeSession = saved.copyWith(messages: _activeSession?.messages);
      _sessions = _sessions.map((s) => s.id == id ? saved : s).toList();
      notifyListeners();
    } catch (e) {
      _errorMessage = '切换会话工作区失败: $e';
      notifyListeners();
    }
  }

  void setChannelAndModel({int? channelId, String? model}) {
    if (channelId != null) {
      _selectedChannelId = channelId;
      final ch = selectedChannel;
      if (model == null &&
          ch != null &&
          ch.models.isNotEmpty &&
          !ch.models.contains(_selectedModel)) {
        _selectedModel = ch.models.first;
      }
    }
    if (model != null) {
      _selectedModel = model;
    }
    if (_activeSession != null) {
      final updated = _activeSession!.copyWith(
        userChannelId: _selectedChannelId,
        modelName: _selectedModel,
      );
      _activeSession = updated;
      unawaited(updateActiveSessionSettings(updated));
    }
    notifyListeners();
  }

  Future<bool> attachFile({
    required String name,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    _isUploadingFile = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final uploaded = await _api.uploadFile(
        name: name,
        bytes: bytes,
        mimeType: mimeType,
      );
      _pendingAttachments.add(uploaded);
      return true;
    } catch (e) {
      _errorMessage = '上传文件失败: $e';
      return false;
    } finally {
      _isUploadingFile = false;
      notifyListeners();
    }
  }

  void removeAttachment(String fileId) {
    _pendingAttachments.removeWhere((f) => f.id == fileId);
    notifyListeners();
  }

  Future<void> sendMessage(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty && _pendingAttachments.isEmpty) return;
    if (_isStreaming) return;
    if (!instanceController.httpHealthy) {
      _errorMessage = 'Veloce Lab 服务未就绪，请先启动本地 PRoot 实例';
      notifyListeners();
      return;
    }
    if (_selectedModel.isEmpty) {
      _errorMessage = '请先在底部选择一个渠道和模型（若无渠道，可先点右上角 Web 图标添加渠道）';
      notifyListeners();
      return;
    }

    _errorMessage = null;
    var session = _activeSession;
    if (session == null) {
      session = await createNewSession(
        title: text.isNotEmpty
            ? (text.length > 24 ? '${text.substring(0, 24)}…' : text)
            : _pendingAttachments.first.name,
      );
      if (session == null) return;
    }

    // Build prompt content with uploaded file references/extracts
    final attachments = List<UploadedFileItem>.from(_pendingAttachments);
    _pendingAttachments.clear();

    final contentBuf = StringBuffer();
    if (attachments.isNotEmpty) {
      for (final f in attachments) {
        contentBuf.writeln('[附件: ${f.name} (id=${f.id}, ${f.mimeType})]');
        if (f.extractedText.isNotEmpty) {
          final snippet = f.extractedText.length > 12000
              ? '${f.extractedText.substring(0, 12000)}\n...(已截断)'
              : f.extractedText;
          contentBuf.writeln('```');
          contentBuf.writeln(snippet);
          contentBuf.writeln('```');
        }
      }
      if (text.isNotEmpty) contentBuf.writeln();
    }
    contentBuf.write(text);

    final displayBuf = StringBuffer();
    if (attachments.isNotEmpty) {
      displayBuf.writeln(
        attachments.map((f) => '📎 ${f.name}').join('  '),
      );
    }
    if (text.isNotEmpty) displayBuf.write(text);

    final userMsg = ChatMessageItem(
      id: 'local_${DateTime.now().microsecondsSinceEpoch}',
      role: 'user',
      content: contentBuf.toString(),
      displayContent: displayBuf.toString(),
      createdAt: DateTime.now().toIso8601String(),
    );

    final historyMessages = [...session.messages, userMsg];
    _activeSession = session.copyWith(messages: historyMessages);

    _isStreaming = true;
    _activeRunId = '';
    _streamingContent = '';
    _streamingReasoning = '';
    _streamingStatus = '正在连接模型...';
    _streamingTools.clear();
    _streamingOperations.clear();
    _streamingTimeline.clear();
    _pendingApprovals = const [];
    notifyListeners();

    // Backend automatically loads prior messages from SQLite for `session_id`,
    // so only send the new user message to avoid duplicating conversation history.
    final apiMessages = [
      {
        'role': userMsg.role,
        'content': userMsg.content,
        if (userMsg.displayContent != null)
          'display_content': userMsg.displayContent,
      },
    ];

    final effectiveRunMode =
        ['assistant', 'chat', 'agent_group'].contains(session.runMode)
            ? session.runMode
            : 'assistant';

    final stream = _api.streamCompletion(
      sessionId: session.id,
      model: _selectedModel,
      channelId: _selectedChannelId,
      messages: apiMessages,
      workspaceId: session.workspaceId.isNotEmpty
          ? session.workspaceId
          : _selectedWorkspaceId,
      connectorDeviceId: session.connectorDeviceId.isNotEmpty
          ? session.connectorDeviceId
          : effectiveDeviceId,
      workspacePath: session.workspacePath.isNotEmpty
          ? session.workspacePath
          : effectiveWorkspacePath,
      runMode: effectiveRunMode,
      agentId: session.agentId,
      skillIds: session.skillIds,
      mcpServerIds: session.mcpServerIds,
      knowledgeBaseIds: session.knowledgeBaseIds,
      connectorApprovalMode: session.connectorApprovalMode,
      connectorAutoApprove: session.connectorAutoApprove,
      // In `assistant` mode, backend's SSE stream parser only extracts `delta.content`
      // and drops `delta.tool_calls` (producing empty responses when the model calls tools).
      // Keeping `stream: false` + `progress_stream: true` matches Web Chat.tsx and
      // delivers full tool calls, reasoning, operations, and text over SSE.
      upstreamStream: effectiveRunMode == 'chat',
      maxTokens: session.maxTokens > 0 ? session.maxTokens : null,
      temperature: session.temperature,
      reasoningEffort: session.reasoningEffort,
      autoCompressContext: session.autoCompressContext,
    );

    final completer = Completer<void>();
    _streamSub = stream.listen(
      (event) {
        final type = event.type;
        final p = event.payload;
        if (p['run_id'] != null) {
          final nextRunId = p['run_id'].toString();
          if (nextRunId.isNotEmpty && nextRunId != _activeRunId) {
            _activeRunId = nextRunId;
            _startApprovalPolling();
          }
        }
        if (type == 'status') {
          final msg = (p['message'] ?? '').toString();
          _streamingStatus = _friendlyStatus(msg);
        } else if (type == 'text') {
          final delta = (p['delta'] ?? p['text'] ?? '').toString();
          final round = (p['round'] as num?)?.toInt() ?? 1;
          if (delta.isNotEmpty) {
            _streamingContent += delta;
            _appendStreamingText(delta, round: round);
          }
        } else if (type == 'reasoning' || type == 'thinking') {
          final delta = (p['delta'] ?? p['text'] ?? '').toString();
          _streamingReasoning += delta;
          _upsertStreamingOperation(
            OperationRecordItem(
              id: 'live_reasoning',
              type: 'reasoning',
              status: 'running',
              title: '思考过程',
              outputText: _streamingReasoning,
            ),
          );
        } else if (type == 'operation') {
          final op = OperationRecordItem.fromOperationJson(p);
          _upsertStreamingOperation(op);
          if (op.isPendingApproval) {
            _streamingStatus = '等待权限审批...';
            unawaited(_pollPendingApprovalsOnce());
          }
        } else if (type == 'tool_call' || type == 'tool_start') {
          final op = OperationRecordItem.fromToolCallJson(p);
          _upsertStreamingOperation(op);
          if (op.toolName.isNotEmpty && !_streamingTools.contains(op.toolName)) {
            _streamingTools.add(op.toolName);
          }
          if (op.isPendingApproval) {
            _streamingStatus = '等待权限审批...';
            unawaited(_pollPendingApprovalsOnce());
          }
        } else if (type == 'error') {
          _errorMessage = (p['error'] ?? p['message'] ?? '生成出错').toString();
        } else if (type == 'done' || type == 'complete') {
          final msgObj = p['message'];
          final finalContent = msgObj is Map
              ? (msgObj['content'] ?? '').toString()
              : (p['content'] ?? '').toString();
          if (_streamingContent.isEmpty && finalContent.isNotEmpty) {
            _streamingContent = finalContent;
            _appendStreamingText(finalContent, round: 1);
          }
        }
        notifyListeners();
      },
      onError: (Object err) {
        _errorMessage = err.toString();
        if (!completer.isCompleted) completer.complete();
      },
      onDone: () {
        if (!completer.isCompleted) completer.complete();
      },
      cancelOnError: true,
    );

    await completer.future;
    await _finishStreaming();
  }

  String _friendlyStatus(String raw) {
    if (raw == 'loading_tools') return '正在加载工具...';
    if (raw == 'stream_started' || raw == 'assistant_started') return '正在生成...';
    if (raw == 'model_round') return '正在继续执行下一轮推理...';
    if (raw.startsWith('retrying:')) return '请求重试中 (${raw.substring(9)})...';
    return raw.isEmpty ? '正在执行...' : raw;
  }

  void _appendStreamingText(String delta, {int round = 1}) {
    if (_streamingTimeline.isNotEmpty &&
        _streamingTimeline.last.isText &&
        _streamingTimeline.last.round == round) {
      _streamingTimeline[_streamingTimeline.length - 1] =
          _streamingTimeline.last
              .copyWithText('${_streamingTimeline.last.text}$delta');
    } else {
      _streamingTimeline.add(
        TimelineSegment.text(
          id: 'live_text_${_streamingTimeline.length}_r$round',
          round: round,
          text: delta,
        ),
      );
    }
  }

  void _upsertStreamingOperation(OperationRecordItem incoming) {
    final idx = _streamingOperations.indexWhere((e) => e.id == incoming.id);
    OperationRecordItem merged = incoming;
    if (idx < 0) {
      _streamingOperations.add(incoming);
    } else {
      merged = _streamingOperations[idx].mergeWith(incoming);
      _streamingOperations[idx] = merged;
    }

    final segIdx = _streamingTimeline
        .indexWhere((s) => s.isOperation && s.operation!.id == incoming.id);
    if (segIdx < 0) {
      _streamingTimeline.add(
        TimelineSegment.operation(id: incoming.id, op: merged),
      );
    } else {
      _streamingTimeline[segIdx] =
          _streamingTimeline[segIdx].copyWithOperation(merged);
    }
  }

  void _startApprovalPolling() {
    _stopApprovalPolling();
    if (_activeRunId.isEmpty) return;
    unawaited(_pollPendingApprovalsOnce());
    _approvalPollTimer = Timer.periodic(
      const Duration(milliseconds: 1200),
      (_) => unawaited(_pollPendingApprovalsOnce()),
    );
  }

  void _stopApprovalPolling() {
    _approvalPollTimer?.cancel();
    _approvalPollTimer = null;
  }

  Future<void> _pollPendingApprovalsOnce() async {
    final runId = _activeRunId.isNotEmpty
        ? _activeRunId
        : (_activeSession?.latestRunId ?? '');
    if (runId.isEmpty) return;
    try {
      final list = await _api.fetchPendingApprovals(runId);
      final changed = list.length != _pendingApprovals.length ||
          list.any((item) => !_pendingApprovals.any((p) => p.id == item.id));
      if (changed) {
        _pendingApprovals = list;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> decideApproval(String taskId, {required bool approved}) async {
    if (_decidingApprovalIds.contains(taskId)) return;
    _decidingApprovalIds.add(taskId);
    notifyListeners();
    try {
      await _api.decideApproval(taskId, approved: approved);
      _pendingApprovals =
          _pendingApprovals.where((t) => t.id != taskId).toList();
    } catch (e) {
      _errorMessage = '提交审批决定失败: $e';
    } finally {
      _decidingApprovalIds.remove(taskId);
      notifyListeners();
    }
  }

  Future<void> renameActiveSession(String newTitle) async {
    final session = _activeSession;
    if (session == null) return;
    await renameSession(session.id, newTitle);
  }

  Future<void> renameSession(String sessionId, String newTitle) async {
    final trimmed = newTitle.trim();
    if (trimmed.isEmpty) return;
    final target = _activeSession?.id == sessionId
        ? _activeSession!
        : _sessions.firstWhere(
            (s) => s.id == sessionId,
            orElse: () => ChatSessionItem(id: sessionId, title: trimmed),
          );
    final updated = target.copyWith(title: trimmed);
    try {
      final saved = await _api.saveSessionSnapshot(updated);
      if (_activeSession?.id == sessionId) {
        _activeSession = saved.copyWith(messages: _activeSession?.messages);
      }
      _sessions = _sessions.map((s) => s.id == sessionId ? saved : s).toList();
      notifyListeners();
    } catch (e) {
      _errorMessage = '重命名会话失败: $e';
      notifyListeners();
    }
  }

  Future<void> regenerateSessionTitle(String sessionId) async {
    try {
      final title = await _api.regenerateTitle(sessionId);
      if (title != null && title.trim().isNotEmpty) {
        final t = title.trim();
        if (_activeSession?.id == sessionId) {
          _activeSession = _activeSession!.copyWith(title: t);
        }
        _sessions = _sessions
            .map((s) => s.id == sessionId ? s.copyWith(title: t) : s)
            .toList();
        notifyListeners();
      }
    } catch (e) {
      _errorMessage = '重生成标题失败: $e';
      notifyListeners();
    }
  }

  Future<void> restartFromMessage(String messageId) async {
    final session = _activeSession;
    if (session == null || _isStreaming) return;
    try {
      await _api.restartFromMessage(session.id, messageId);
      await refreshActiveSession();
    } catch (e) {
      _errorMessage = '重发/重置消息失败: $e';
      notifyListeners();
    }
  }

  Future<void> stopGeneration() async {
    final runId = _activeRunId.isNotEmpty
        ? _activeRunId
        : (_activeSession?.latestRunId ?? '');
    _stopApprovalPolling();
    await _streamSub?.cancel();
    _streamSub = null;
    if (runId.isNotEmpty) {
      try {
        await _api.stopRun(runId);
      } catch (e) {
        _errorMessage = '停止执行失败: $e';
      }
    }
    if (_activeSession != null && _activeSession!.hasRunningBackendRun) {
      _activeSession = _activeSession!.copyWith(latestRunStatus: 'cancelled');
    }
    if (_isStreaming) {
      await _finishStreaming();
    } else {
      notifyListeners();
      await refreshActiveSession();
    }
  }

  Future<void> _finishStreaming() async {
    _stopApprovalPolling();
    if (_streamingContent.isNotEmpty ||
        _streamingReasoning.isNotEmpty ||
        _streamingOperations.isNotEmpty) {
      final assistantMsg = ChatMessageItem(
        id: 'local_asst_${DateTime.now().microsecondsSinceEpoch}',
        role: 'assistant',
        content: _streamingContent,
        reasoning: _streamingReasoning,
        toolSummaries: List<String>.from(_streamingTools),
        operations: List<OperationRecordItem>.from(_streamingOperations),
        timeline: List<TimelineSegment>.from(_streamingTimeline),
        createdAt: DateTime.now().toIso8601String(),
      );
      if (_activeSession != null) {
        _activeSession = _activeSession!.copyWith(
          messages: [..._activeSession!.messages, assistantMsg],
        );
      }
    }
    _isStreaming = false;
    _activeRunId = '';
    _streamingContent = '';
    _streamingReasoning = '';
    _streamingStatus = '';
    _streamingTools.clear();
    _streamingOperations.clear();
    _streamingTimeline.clear();
    _streamingTimeline.clear();
    _pendingApprovals = const [];
    notifyListeners();

    await refreshActiveSession();
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  void _startAutoRefreshLoop() {
    _autoRefreshTimer?.cancel();
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!instanceController.httpHealthy ||
          _isStreaming ||
          _isLoadingData ||
          _isLoadingSession ||
          _authRequired) {
        return;
      }
      if (_activeSession != null) {
        unawaited(_silentRefreshActiveSession());
      }
    });
  }

  Future<void> _silentRefreshActiveSession() async {
    final current = _activeSession;
    if (current == null || current.id.isEmpty) return;
    try {
      final detail = await _api.getSession(current.id);
      final runIdToCheck =
          _activeRunId.isNotEmpty ? _activeRunId : detail.latestRunId;
      final approvals = runIdToCheck.isNotEmpty
          ? await _api
              .fetchPendingApprovals(runIdToCheck)
              .catchError((_) => _pendingApprovals)
          : const <PendingApprovalTask>[];

      final prevLast =
          current.messages.isNotEmpty ? current.messages.last : null;
      final nextLast = detail.messages.isNotEmpty ? detail.messages.last : null;

      final messagesChanged =
          current.messages.length != detail.messages.length ||
              prevLast?.id != nextLast?.id ||
              prevLast?.content != nextLast?.content ||
              prevLast?.operations.length != nextLast?.operations.length ||
              prevLast?.timeline.length != nextLast?.timeline.length ||
              current.latestRunStatus != detail.latestRunStatus ||
              current.title != detail.title;

      final approvalsChanged =
          approvals.length != _pendingApprovals.length ||
              approvals
                  .any((a) => !_pendingApprovals.any((p) => p.id == a.id));

      if (messagesChanged || approvalsChanged) {
        _activeSession = detail;
        _pendingApprovals = approvals;
        if (messagesChanged) {
          _usage = await _api
              .fetchSessionUsage(current.id)
              .catchError((_) => _usage);
          _sessions = await _api.fetchSessions().catchError((_) => _sessions);
        }
        notifyListeners();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    _stopApprovalPolling();
    _streamSub?.cancel();
    instanceController.removeListener(_onInstanceChanged);
    _api.dispose();
    super.dispose();
  }
}
