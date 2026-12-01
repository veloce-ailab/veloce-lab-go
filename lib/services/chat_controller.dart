import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/chat_models.dart';
import '../models/workspace_tools_models.dart';
import 'instance_controller.dart';
import 'veloce_api_client.dart';
import 'veloce_api_workspace_ext.dart';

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
  bool _showArchived = false;
  final Set<String> _pinnedSessionIds = {};
  bool _forkEnabled = false;
  RuntypeState _runtypeState = const RuntypeState();
  List<SessionTaskItem> _sessionTasks = const [];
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
  bool _inNewChatDraft = false;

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
  bool get showArchived => _showArchived;
  Set<String> get pinnedSessionIds => Set.unmodifiable(_pinnedSessionIds);
  bool isPinned(String sessionId) => _pinnedSessionIds.contains(sessionId);
  bool get forkEnabled => _forkEnabled;
  RuntypeState get runtypeState => _runtypeState;
  List<SessionTaskItem> get sessionTasks => _sessionTasks;
  ChatSessionItem? get activeSession => _activeSession;

  void setSortMode(SessionSortMode mode) {
    if (_sortMode == mode) return;
    _sortMode = mode;
    notifyListeners();
  }

  void setShowArchived(bool value) {
    if (_showArchived == value) return;
    _showArchived = value;
    notifyListeners();
  }

  Future<void> togglePinSession(String sessionId) async {
    if (_pinnedSessionIds.contains(sessionId)) {
      _pinnedSessionIds.remove(sessionId);
    } else {
      _pinnedSessionIds.add(sessionId);
    }
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('pinnedSessions', _pinnedSessionIds.toList());
    } catch (_) {}
  }

  Future<void> _loadPinnedSessions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList('pinnedSessions');
      if (saved != null) {
        _pinnedSessionIds
          ..clear()
          ..addAll(saved);
      }
    } catch (_) {}
  }

  bool hasPendingApprovalFor(ChatSessionItem s) {
    if (_activeSession?.id == s.id && _pendingApprovals.isNotEmpty) return true;
    return s.latestRunStatus == 'pending_approval' ||
        s.latestRunStatus == 'approval_required';
  }

  /// Generated files reported by the assistant via `report_generated_file`.
  List<GeneratedFileItem> get generatedFiles {
    final session = _activeSession;
    if (session == null) return const [];
    final byPath = <String, GeneratedFileItem>{};
    for (final msg in session.messages) {
      for (final op in msg.operations) {
        if (op.toolName == 'report_generated_file' && !op.isFailed) {
          String path = op.path;
          String name = '';
          String desc = '';
          if (op.inputText.trim().startsWith('{')) {
            try {
              final decoded = jsonDecode(op.inputText);
              if (decoded is Map) {
                path = (decoded['path'] ?? path).toString();
                name = (decoded['name'] ?? '').toString();
                desc = (decoded['description'] ?? '').toString();
              }
            } catch (_) {}
          }
          if (path.isNotEmpty) {
            final fallbackName =
                path.contains('/') ? path.split('/').last : path;
            byPath[path] = GeneratedFileItem(
              path: path,
              name: name.isNotEmpty ? name : fallbackName,
              description: desc,
            );
          }
        }
      }
    }
    return byPath.values.toList();
  }

  /// Active structured `ask_user` prompt if the last message is from assistant
  /// and contains an unanswered `ask_user` tool call.
  AskUserPrompt? get activeAskUserPrompt {
    final session = _activeSession;
    if (session == null || session.messages.isEmpty || _isStreaming) return null;
    final last = session.messages.last;
    if (!last.isAssistant) return null;
    for (final op in last.operations.reversed) {
      if (op.toolName == 'ask_user' && !op.isFailed) {
        for (final candidate in [op.outputText, op.inputText]) {
          if (candidate.trim().startsWith('{')) {
            try {
              final decoded = jsonDecode(candidate);
              if (decoded is Map) {
                final prompt =
                    AskUserPrompt.fromJson(Map<String, dynamic>.from(decoded));
                if (prompt.question.isNotEmpty) return prompt;
              }
            } catch (_) {}
          }
        }
      }
    }
    return null;
  }

  String exportActiveSessionMarkdown() {
    final s = _activeSession;
    if (s == null) return '';
    final buf = StringBuffer();
    buf.writeln('# ${s.title}');
    buf.writeln();
    buf.writeln('- Session ID: `${s.id}`');
    if (s.modelName.isNotEmpty) buf.writeln('- Model: `${s.modelName}`');
    buf.writeln();
    for (final m in s.messages) {
      final roleLabel = m.isUser ? 'User' : (m.isAssistant ? 'Assistant' : m.role);
      buf.writeln('## $roleLabel');
      buf.writeln();
      if (m.content.isNotEmpty) buf.writeln(m.content);
      buf.writeln();
    }
    return buf.toString();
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
    final archiveFiltered =
        _sessions.where((s) => s.archived == _showArchived);
    final base = _selectedWorkspaceId.isEmpty
        ? archiveFiltered.toList()
        : archiveFiltered
            .where((s) =>
                s.workspaceId == _selectedWorkspaceId ||
                (s.workspaceId.isEmpty &&
                    selectedWorkspace?.path == defaultWorkspacePath))
            .toList();

    base.sort((a, b) {
      final pinA = _pinnedSessionIds.contains(a.id) ? 0 : 1;
      final pinB = _pinnedSessionIds.contains(b.id) ? 0 : 1;
      if (pinA != pinB) return pinA.compareTo(pinB);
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
    await _loadPinnedSessions();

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
        _api.fetchSessions(includeArchived: true).catchError((Object e) {
          if (e is VeloceAuthRequiredException) throw e;
          return <ChatSessionItem>[];
        }),
        _api.fetchAgents().catchError((Object _) => <AgentItem>[]),
        _api.fetchSkills().catchError((Object _) => <NamedResourceItem>[]),
        _api.fetchMcpServers().catchError((Object _) => <NamedResourceItem>[]),
        _api.fetchKnowledgeBases().catchError((Object _) => <NamedResourceItem>[]),
        _api.fetchDevices().catchError((Object _) => <ConnectorDeviceItem>[]),
        _api.checkForkEnabled().catchError((Object _) => false),
      ]);

      _catalog = results[0] as List<ChannelCatalogItem>;
      _workspaces = results[1] as List<WorkspaceItem>;
      _sessions = results[2] as List<ChatSessionItem>;
      _agents = results[3] as List<AgentItem>;
      _skills = results[4] as List<NamedResourceItem>;
      _mcpServers = results[5] as List<NamedResourceItem>;
      _knowledgeBases = results[6] as List<NamedResourceItem>;
      _devices = results[7] as List<ConnectorDeviceItem>;
      _forkEnabled = results[8] as bool;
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

      // Auto-select latest session if none active and user is not in a new-chat draft
      if (_activeSession == null && !_inNewChatDraft && filteredSessions.isNotEmpty) {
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
    _inNewChatDraft = false;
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
      _runtypeState = await _api
          .fetchRuntypeState(sessionId)
          .catchError((_) => const RuntypeState());
      _sessionTasks = await _api
          .fetchSessionTasks(sessionId)
          .catchError((_) => const <SessionTaskItem>[]);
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
      final sessions = await _api
          .fetchSessions(includeArchived: true)
          .catchError((_) => _sessions);
      _sessions = sessions;
      _runtypeState = await _api
          .fetchRuntypeState(id)
          .catchError((_) => _runtypeState);
      _sessionTasks = await _api
          .fetchSessionTasks(id)
          .catchError((_) => _sessionTasks);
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

  /// Enters a clean draft state for a new conversation without creating an
  /// empty session on the server yet. The session is created on first send.
  void startNewChatDraft() {
    _inNewChatDraft = true;
    _activeSession = null;
    _usage = const SessionUsageInfo();
    _runtypeState = const RuntypeState();
    _sessionTasks = const [];
    _pendingApprovals = const [];
    _pendingAttachments.clear();
    _errorMessage = null;
    notifyListeners();
  }

  Future<ChatSessionItem?> createNewSession({
    String? title,
    bool clearAttachments = true,
  }) async {
    try {
      final created = await _api.createSession(
        title: title ?? '新会话',
        modelName: _selectedModel,
        userChannelId: _selectedChannelId,
        workspaceId: _selectedWorkspaceId,
        workspacePath: effectiveWorkspacePath,
      );
      _inNewChatDraft = false;
      _sessions = [created, ..._sessions];
      _activeSession = created;
      _usage = const SessionUsageInfo();
      if (clearAttachments) _pendingAttachments.clear();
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
        clearAttachments: false,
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

  Future<void> archiveSession(String sessionId, bool archived) async {
    try {
      await _api.archiveSession(sessionId, archived);
      _sessions = _sessions
          .map((s) => s.id == sessionId ? s.copyWith(archived: archived) : s)
          .toList();
      if (_activeSession?.id == sessionId) {
        _activeSession = _activeSession!.copyWith(archived: archived);
      }
      notifyListeners();
    } catch (e) {
      _errorMessage = '归档操作失败: $e';
      notifyListeners();
    }
  }

  Future<bool> forkFromMessage(String messageId) async {
    final sessionId = _activeSession?.id;
    if (sessionId == null || sessionId.isEmpty) return false;
    try {
      final newId = await _api.forkSession(sessionId, messageId);
      if (newId.isEmpty) return false;
      _sessions = await _api
          .fetchSessions(includeArchived: true)
          .catchError((_) => _sessions);
      await selectSession(newId);
      return true;
    } catch (e) {
      _errorMessage = '分支会话失败: $e';
      notifyListeners();
      return false;
    }
  }

  Future<void> setRuntypeGoal(String goal) async {
    var session = _activeSession;
    if (session == null) {
      session = await createNewSession();
      if (session == null) return;
    }
    try {
      _runtypeState = await _api.setRuntypeGoal(session.id, goal.trim());
      notifyListeners();
    } catch (e) {
      _errorMessage = '设置目标失败: $e';
      notifyListeners();
    }
  }

  Future<void> toggleRuntypePlanMode() async {
    var session = _activeSession;
    if (session == null) {
      session = await createNewSession();
      if (session == null) return;
    }
    try {
      final next = _runtypeState.isPlanMode ? 'chat' : 'plan';
      _runtypeState = await _api.setRuntypeMode(session.id, next);
      notifyListeners();
    } catch (e) {
      _errorMessage = '切换计划模式失败: $e';
      notifyListeners();
    }
  }

  Future<void> approveRuntypePlan() async {
    final sessionId = _activeSession?.id;
    if (sessionId == null || sessionId.isEmpty) return;
    try {
      _runtypeState = await _api.updateRuntypePlan(
        sessionId,
        approved: true,
        deferRun: true,
      );
      notifyListeners();
      final prompt = _runtypeState.deferredRunPrompt;
      if (prompt != null && prompt.trim().isNotEmpty) {
        await sendMessage(prompt);
      }
    } catch (e) {
      _errorMessage = '批准计划失败: $e';
      notifyListeners();
    }
  }

  Future<void> reviseRuntypePlan(String feedback) async {
    final sessionId = _activeSession?.id;
    if (sessionId == null || sessionId.isEmpty) return;
    try {
      _runtypeState = await _api.updateRuntypePlan(
        sessionId,
        approved: false,
        feedback: feedback.trim(),
        deferRun: true,
      );
      notifyListeners();
      final prompt = _runtypeState.deferredRunPrompt;
      if (prompt != null && prompt.trim().isNotEmpty) {
        await sendMessage(prompt);
      }
    } catch (e) {
      _errorMessage = '提交计划修订失败: $e';
      notifyListeners();
    }
  }

  Future<void> clearRuntypePlan() async {
    final sessionId = _activeSession?.id;
    if (sessionId == null || sessionId.isEmpty) return;
    try {
      _runtypeState = await _api.updateRuntypePlan(sessionId, clear: true);
      notifyListeners();
    } catch (e) {
      _errorMessage = '清空计划失败: $e';
      notifyListeners();
    }
  }

  Future<void> addSessionTask(String title, {String description = ''}) async {
    final sessionId = _activeSession?.id;
    if (sessionId == null || sessionId.isEmpty || title.trim().isEmpty) return;
    try {
      final created = await _api.createSessionTask(
        sessionId,
        title: title.trim(),
        description: description.trim(),
      );
      _sessionTasks = [..._sessionTasks, created];
      notifyListeners();
    } catch (e) {
      _errorMessage = '创建任务失败: $e';
      notifyListeners();
    }
  }

  Future<void> updateSessionTaskStatus(String taskId, String status) async {
    final sessionId = _activeSession?.id;
    if (sessionId == null || sessionId.isEmpty) return;
    try {
      final updated = await _api.updateSessionTask(
        sessionId,
        taskId,
        status: status,
      );
      _sessionTasks =
          _sessionTasks.map((t) => t.id == taskId ? updated : t).toList();
      notifyListeners();
    } catch (e) {
      _errorMessage = '更新任务状态失败: $e';
      notifyListeners();
    }
  }

  Future<void> deleteSessionTask(String taskId) async {
    final sessionId = _activeSession?.id;
    if (sessionId == null || sessionId.isEmpty) return;
    try {
      await _api.deleteSessionTask(sessionId, taskId);
      _sessionTasks = _sessionTasks.where((t) => t.id != taskId).toList();
      notifyListeners();
    } catch (e) {
      _errorMessage = '删除任务失败: $e';
      notifyListeners();
    }
  }

  void attachUploadedFile(UploadedFileItem item) {
    if (_pendingAttachments.any((a) => a.id == item.id)) return;
    _pendingAttachments.add(item);
    notifyListeners();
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
          _sessions = await _api
              .fetchSessions(includeArchived: true)
              .catchError((_) => _sessions);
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
