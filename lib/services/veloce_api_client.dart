import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/chat_models.dart';
import '../models/settings_models.dart';

class VeloceAuthRequiredException implements Exception {
  final String message;
  VeloceAuthRequiredException([this.message = '需要登录后访问 Veloce Lab API']);

  @override
  String toString() => message;
}

/// Raised when a route exists in the web console but is not served by the
/// running build. Yumeri falls back to the SPA document with HTTP 200 for
/// unknown `/api/*` paths, so a JSON decode failure is really "not available".
class VeloceEndpointUnavailableException implements Exception {
  final String path;
  VeloceEndpointUnavailableException([this.path = '']);

  @override
  String toString() =>
      path.isEmpty ? '当前服务端版本不支持该功能' : '当前服务端版本不支持 $path';
}

class VeloceApiClient {
  String baseUrl;
  String? bearerToken;
  String? _cookieHeader;
  final http.Client _client = http.Client();

  VeloceApiClient({required this.baseUrl, this.bearerToken});

  String? get cookieHeader => _cookieHeader;

  void setCookieHeader(String? value) {
    _cookieHeader = value;
    _cookies.clear();
    if (value != null && value.isNotEmpty) {
      for (final part in value.split(';')) {
        final eq = part.indexOf('=');
        if (eq > 0) {
          _cookies[part.substring(0, eq).trim()] = part.substring(eq + 1).trim();
        }
      }
    }
  }

  bool get hasSessionCookie =>
      _cookieHeader != null && _cookieHeader!.isNotEmpty;

  Map<String, String> _headers({bool jsonBody = true}) {
    final h = <String, String>{
      'Accept': 'application/json',
    };
    if (jsonBody) {
      h['Content-Type'] = 'application/json';
    }
    if (_cookieHeader != null && _cookieHeader!.isNotEmpty) {
      h['Cookie'] = _cookieHeader!;
    }
    if (bearerToken != null && bearerToken!.trim().isNotEmpty) {
      h['Authorization'] = 'Bearer ${bearerToken!.trim()}';
    }
    return h;
  }

  final Map<String, String> _cookies = {};

  void _captureCookies(http.BaseResponse resp) {
    final raw = resp.headers['set-cookie'];
    if (raw == null || raw.isEmpty) return;
    // Split multiple Set-Cookie headers safely without breaking on commas inside
    // `Expires=Mon, 30 Nov 2026 ...` date values.
    final parts = raw.split(RegExp(r',(?=\s*[A-Za-z0-9_\-]+=)'));
    for (final segment in parts) {
      final semi = segment.indexOf(';');
      final pair = (semi >= 0 ? segment.substring(0, semi) : segment).trim();
      final eq = pair.indexOf('=');
      if (eq > 0) {
        final name = pair.substring(0, eq).trim();
        final value = pair.substring(eq + 1).trim();
        if (name.isNotEmpty) {
          _cookies[name] = value;
        }
      }
    }
    if (_cookies.isNotEmpty) {
      _cookieHeader =
          _cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
    }
  }

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  dynamic _decodeResponse(http.Response resp, {String path = ''}) {
    _captureCookies(resp);
    if (resp.statusCode == 401) {
      throw VeloceAuthRequiredException();
    }
    // Always decode as UTF-8 because YumeriJS returns `application/json`
    // without `; charset=utf-8`, which causes http.Response.body to default to Latin-1.
    final text = utf8.decode(resp.bodyBytes, allowMalformed: true);
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      String detail = 'HTTP ${resp.statusCode}';
      try {
        final obj = jsonDecode(text);
        if (obj is Map && obj['error'] != null) {
          detail = obj['error'].toString();
        }
      } catch (_) {}
      throw Exception(detail);
    }
    if (text.trim().isEmpty) return null;
    final trimmed = text.trimLeft();
    // An unknown route is answered with the SPA document instead of JSON.
    if (trimmed.startsWith('<')) {
      throw VeloceEndpointUnavailableException(path);
    }
    try {
      return jsonDecode(text);
    } on FormatException {
      throw VeloceEndpointUnavailableException(path);
    }
  }

  Map<String, dynamic> _asMap(dynamic data) =>
      data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};

  Future<bool> login(String identifier, String password) async {
    final resp = await _client.post(
      _uri('/auth/password/login'),
      headers: _headers(),
      body: jsonEncode({
        'identifier': identifier,
        'password': password,
      }),
    );
    _captureCookies(resp);
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return true;
    }
    final text = utf8.decode(resp.bodyBytes, allowMalformed: true);
    String detail = 'HTTP ${resp.statusCode}';
    try {
      final obj = jsonDecode(text);
      if (obj is Map && obj['error'] != null) {
        detail = obj['error'].toString();
      }
    } catch (_) {}
    throw Exception(detail);
  }

  Future<List<ChannelCatalogItem>> fetchCatalog() async {
    final resp = await _client.get(
      _uri('/api/user/catalog'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(resp);
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => ChannelCatalogItem.fromJson(Map<String, dynamic>.from(e)))
          .where((c) => c.enabled)
          .toList();
    }
    return const [];
  }

  Future<List<WorkspaceItem>> fetchWorkspaces() async {
    final resp = await _client.get(
      _uri('/api/user/advanced-chat/workspaces'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(resp);
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => WorkspaceItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }

  Future<WorkspaceItem> createWorkspace({
    required String name,
    required String path,
    String location = 'device',
    String deviceId = '',
  }) async {
    final resp = await _client.post(
      _uri('/api/user/advanced-chat/workspaces'),
      headers: _headers(),
      body: jsonEncode({
        'name': name,
        'path': path,
        'location': location,
        if (deviceId.isNotEmpty) 'device_id': deviceId,
      }),
    );
    final data = _decodeResponse(resp);
    return WorkspaceItem.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<List<ConnectorDeviceItem>> fetchDevices() async {
    final resp = await _client.get(
      _uri('/api/user/advanced-chat/devices'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(resp);
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => ConnectorDeviceItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }

  Future<void> deleteWorkspace(String workspaceId) async {
    final resp = await _client.delete(
      _uri('/api/user/advanced-chat/workspaces/$workspaceId'),
      headers: _headers(jsonBody: false),
    );
    _decodeResponse(resp);
  }

  Future<List<AgentItem>> fetchAgents() async {
    final resp = await _client.get(
      _uri('/api/user/advanced-chat/agents'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(resp);
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => AgentItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }

  Future<List<ChatSessionItem>> fetchSessions({
    bool includeArchived = false,
  }) async {
    final resp = await _client.get(
      _uri('/api/user/advanced-chat/sessions'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(resp);
    if (data is List) {
      final list = data
          .whereType<Map>()
          .map((e) => ChatSessionItem.fromJson(Map<String, dynamic>.from(e)));
      return (includeArchived ? list : list.where((s) => !s.archived)).toList();
    }
    return const [];
  }

  Future<ChatSessionItem> createSession({
    String? title,
    String? modelName,
    int? userChannelId,
    String? workspaceId,
    String? workspacePath,
  }) async {
    final resp = await _client.post(
      _uri('/api/user/advanced-chat/sessions'),
      headers: _headers(),
      body: jsonEncode({
        if (title != null && title.isNotEmpty) 'title': title,
        if (modelName != null && modelName.isNotEmpty) 'model_name': modelName,
        if (userChannelId != null && userChannelId > 0)
          'user_channel_id': userChannelId,
      }),
    );
    final created = ChatSessionItem.fromJson(
      Map<String, dynamic>.from(_decodeResponse(resp) as Map),
    );
    if (workspaceId != null && workspaceId.isNotEmpty) {
      try {
        return await bindSessionWorkspace(created.id, workspaceId);
      } catch (_) {}
    } else if (workspacePath != null && workspacePath.isNotEmpty) {
      try {
        return await saveSessionSnapshot(
          created.copyWith(workspacePath: workspacePath),
        );
      } catch (_) {}
    }
    return created;
  }

  Future<ChatSessionItem> getSession(String sessionId) async {
    final resp = await _client.get(
      _uri('/api/user/advanced-chat/sessions/$sessionId'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(resp);
    return ChatSessionItem.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<ChatSessionItem> saveSessionSnapshot(ChatSessionItem session) async {
    final resp = await _client.put(
      _uri('/api/user/advanced-chat/sessions/${session.id}'),
      headers: _headers(),
      body: jsonEncode({
        'title': session.title,
        'run_mode': session.runMode,
        if (session.agentId.isNotEmpty) 'agent_id': session.agentId,
        'skill_ids': session.skillIds,
        'mcp_server_ids': session.mcpServerIds,
        'knowledge_base_ids': session.knowledgeBaseIds,
        'connector_approval_mode': session.connectorApprovalMode,
        'connector_auto_approve':
            session.connectorApprovalMode == 'full_access' ||
                session.connectorAutoApprove,
        if (session.workspaceId.isNotEmpty) 'workspace_id': session.workspaceId,
        if (session.connectorDeviceId.isNotEmpty)
          'connector_device_id': session.connectorDeviceId,
        if (session.workspacePath.isNotEmpty)
          'connector_workspace_path': session.workspacePath,
        if (session.modelName.isNotEmpty) 'model_name': session.modelName,
        if (session.userChannelId != null && session.userChannelId! > 0)
          'user_channel_id': session.userChannelId,
        if (session.maxTokens > 0) 'max_tokens': session.maxTokens,
        'temperature': session.temperature,
        'reasoning_effort': session.reasoningEffort,
        'auto_compress_context': session.autoCompressContext,
      }),
    );
    final data = _decodeResponse(resp);
    return ChatSessionItem.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<ChatSessionItem> bindSessionWorkspace(
    String sessionId,
    String workspaceId,
  ) async {
    final resp = await _client.put(
      _uri('/api/user/advanced-chat/sessions/$sessionId/workspace'),
      headers: _headers(),
      body: jsonEncode({'workspace_id': workspaceId}),
    );
    final data = _decodeResponse(resp);
    return ChatSessionItem.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<void> deleteSession(String sessionId) async {
    final resp = await _client.delete(
      _uri('/api/user/advanced-chat/sessions/$sessionId'),
      headers: _headers(jsonBody: false),
    );
    _decodeResponse(resp);
  }

  Future<void> clearSessionMessages(String sessionId) async {
    final resp = await _client.delete(
      _uri('/api/user/advanced-chat/sessions/$sessionId/messages'),
      headers: _headers(jsonBody: false),
    );
    _decodeResponse(resp);
  }

  Future<void> compactSession(String sessionId) async {
    final resp = await _client.post(
      _uri('/api/user/advanced-chat/sessions/$sessionId/compact'),
      headers: _headers(),
      body: jsonEncode({}),
    );
    _decodeResponse(resp);
  }

  Future<String?> regenerateTitle(String sessionId) async {
    final resp = await _client.post(
      _uri('/api/user/advanced-chat/sessions/$sessionId/title/regenerate'),
      headers: _headers(),
      body: jsonEncode({}),
    );
    final data = _decodeResponse(resp);
    if (data is Map && data['title'] != null) {
      return data['title'].toString();
    }
    return null;
  }

  Future<SessionUsageInfo> fetchSessionUsage(String sessionId) async {
    final resp = await _client.get(
      _uri('/api/user/advanced-chat/sessions/$sessionId/usage'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(resp);
    if (data is Map) {
      return SessionUsageInfo.fromJson(Map<String, dynamic>.from(data));
    }
    return const SessionUsageInfo();
  }

  Future<UploadedFileItem> uploadFile({
    required String name,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    final resp = await _client.post(
      _uri('/api/user/advanced-chat/files'),
      headers: _headers(),
      body: jsonEncode({
        'name': name,
        'mime_type': mimeType,
        'data': base64Encode(bytes),
        'source': 'upload',
      }),
    );
    final data = _decodeResponse(resp);
    return UploadedFileItem.fromUploadResponse(
      Map<String, dynamic>.from(data as Map),
    );
  }

  Stream<ChatStreamEvent> streamCompletion({
    required String sessionId,
    required String model,
    int? channelId,
    required List<Map<String, dynamic>> messages,
    String? workspaceId,
    String? workspacePath,
    String? connectorDeviceId,
    String? runMode,
    String? agentId,
    List<String>? skillIds,
    List<String>? mcpServerIds,
    List<String>? knowledgeBaseIds,
    String? connectorApprovalMode,
    bool connectorAutoApprove = false,
    bool upstreamStream = false,
    int? maxTokens,
    double? temperature,
    String? reasoningEffort,
    bool autoCompressContext = true,
  }) async* {
    final request = http.Request(
      'POST',
      _uri('/api/user/advanced-chat/completions'),
    );
    request.headers.addAll(_headers());
    request.headers['Accept'] = 'text/event-stream';
    request.body = jsonEncode({
      'session_id': sessionId,
      'model': model,
      if (channelId != null && channelId > 0) 'channel_id': channelId,
      'messages': messages,
      'stream': upstreamStream,
      'progress_stream': true,
      if (workspaceId != null && workspaceId.isNotEmpty)
        'workspace_id': workspaceId,
      if (connectorDeviceId != null && connectorDeviceId.isNotEmpty)
        'connector_device_id': connectorDeviceId,
      if (workspacePath != null && workspacePath.isNotEmpty)
        'connector_workspace_path': workspacePath,
      if (runMode != null && runMode.isNotEmpty) 'mode': runMode,
      if (agentId != null && agentId.isNotEmpty) 'agent_id': agentId,
      if (skillIds != null && skillIds.isNotEmpty) 'skill_ids': skillIds,
      if (mcpServerIds != null && mcpServerIds.isNotEmpty)
        'mcp_server_ids': mcpServerIds,
      if (knowledgeBaseIds != null && knowledgeBaseIds.isNotEmpty)
        'knowledge_base_ids': knowledgeBaseIds,
      if (connectorApprovalMode != null && connectorApprovalMode.isNotEmpty)
        'connector_approval_mode': connectorApprovalMode,
      'connector_auto_approve':
          connectorApprovalMode == 'full_access' || connectorAutoApprove,
      if (maxTokens != null && maxTokens > 0) 'max_tokens': maxTokens,
      if (temperature != null) 'temperature': temperature,
      if (reasoningEffort != null && reasoningEffort.isNotEmpty)
        'reasoning_effort': reasoningEffort,
      'auto_compress_context': autoCompressContext,
    });

    final streamed = await _client.send(request);
    _captureCookies(streamed);

    if (streamed.statusCode == 401) {
      throw VeloceAuthRequiredException();
    }
    if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
      final errBody = await streamed.stream.bytesToString();
      throw Exception(
          'HTTP ${streamed.statusCode}: ${errBody.isEmpty ? "请求失败" : errBody}');
    }

    String currentEvent = 'message';
    final dataLines = <String>[];

    await for (final line in streamed.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter())) {
      if (line.isEmpty) {
        if (dataLines.isNotEmpty) {
          final rawData = dataLines.join('\n').trim();
          dataLines.clear();
          if (rawData.isNotEmpty && rawData != '[DONE]') {
            Map<String, dynamic> payload;
            try {
              final decoded = jsonDecode(rawData);
              payload = decoded is Map
                  ? Map<String, dynamic>.from(decoded)
                  : {'data': decoded};
            } catch (_) {
              payload = {'delta': rawData};
            }
            yield ChatStreamEvent(type: currentEvent, payload: payload);
          }
        }
        currentEvent = 'message';
      } else if (line.startsWith('event:')) {
        currentEvent = line.substring(6).trim();
      } else if (line.startsWith('data:')) {
        dataLines.add(line.substring(5).trimLeft());
      }
    }
  }

  Future<void> stopRun(String runId) async {
    if (runId.isEmpty) return;
    await _client.post(
      _uri('/api/user/advanced-chat/runs/$runId/stop'),
      headers: _headers(),
      body: jsonEncode({}),
    );
  }

  Future<List<PendingApprovalTask>> fetchPendingApprovals(String runId) async {
    if (runId.isEmpty) return const [];
    final resp = await _client.get(
      _uri('/api/user/advanced-chat/runs/$runId/connector-tasks/pending'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(resp);
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => PendingApprovalTask.fromJson(Map<String, dynamic>.from(e)))
          .where((t) => t.status == 'pending_approval')
          .toList();
    }
    return const [];
  }

  Future<void> decideApproval(String taskId, {required bool approved}) async {
    final resp = await _client.post(
      _uri('/api/user/advanced-chat/connector-tasks/$taskId/decision'),
      headers: _headers(),
      body: jsonEncode({
        'approved': approved,
        'decision': approved ? 'approve' : 'reject',
      }),
    );
    _decodeResponse(resp);
  }

  Future<void> restartFromMessage(String sessionId, String messageId) async {
    final resp = await _client.post(
      _uri('/api/user/advanced-chat/sessions/$sessionId/messages/$messageId/restart'),
      headers: _headers(),
      body: jsonEncode({}),
    );
    _decodeResponse(resp);
  }

  Future<List<NamedResourceItem>> fetchSkills() async {
    final resp = await _client.get(
      _uri('/api/user/advanced-chat/skills'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(resp);
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => NamedResourceItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }

  Future<List<NamedResourceItem>> fetchMcpServers() async {
    final resp = await _client.get(
      _uri('/api/user/advanced-chat/mcp-servers'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(resp);
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => NamedResourceItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }

  Future<List<NamedResourceItem>> fetchKnowledgeBases() async {
    final resp = await _client.get(
      _uri('/api/user/advanced-chat/knowledge-bases'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(resp);
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => NamedResourceItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }

  // ---- Admin Channels & Models ----

  Future<List<String>> fetchChannelAdapters() async {
    final resp = await _client.get(
      _uri('/api/channel-adapters'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(resp, path: '/api/channel-adapters');
    if (data is List) {
      return data
          .map((e) => e is Map ? (e['type'] ?? e['id'] ?? '').toString() : e.toString())
          .where((s) => s.isNotEmpty)
          .toList();
    }
    return const [
      'openai',
      'openai-compatible',
      'claude',
      'gemini',
      'deepseek',
      'dashscope',
      'siliconflow',
      'moonshot',
      'xai',
      'zhipu',
    ];
  }

  Future<List<AdminChannelItem>> fetchAdminChannels() async {
    final resp = await _client.get(
      _uri('/api/channels'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(resp);
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => AdminChannelItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }

  Future<AdminChannelItem> createAdminChannel({
    required String name,
    required String type,
    required String baseUrl,
    required String apiKey,
    int priority = 1,
    bool enabled = true,
  }) async {
    final resp = await _client.post(
      _uri('/api/channels'),
      headers: _headers(),
      body: jsonEncode({
        'name': name,
        'type': type,
        'base_url': baseUrl,
        'api_key': apiKey,
        'priority': priority,
        'enabled': enabled,
      }),
    );
    final data = _decodeResponse(resp);
    return AdminChannelItem.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<AdminChannelItem> updateAdminChannel(
    int id, {
    String? name,
    String? type,
    String? baseUrl,
    String? apiKey,
    int? priority,
    bool? enabled,
  }) async {
    final resp = await _client.put(
      _uri('/api/channels/$id'),
      headers: _headers(),
      body: jsonEncode({
        if (name != null) 'name': name,
        if (type != null) 'type': type,
        if (baseUrl != null) 'base_url': baseUrl,
        if (apiKey != null) 'api_key': apiKey,
        if (priority != null) 'priority': priority,
        if (enabled != null) 'enabled': enabled,
      }),
    );
    final data = _decodeResponse(resp);
    return AdminChannelItem.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<void> deleteAdminChannel(int id) async {
    final resp = await _client.delete(
      _uri('/api/channels/$id'),
      headers: _headers(jsonBody: false),
    );
    _decodeResponse(resp);
  }

  Future<Map<String, dynamic>> testChannelHealth(int id) async {
    final resp = await _client.post(
      _uri('/api/channels/$id/health'),
      headers: _headers(),
      body: jsonEncode({}),
    );
    final data = _decodeResponse(resp);
    return data is Map ? Map<String, dynamic>.from(data) : const {};
  }

  Future<List<ChannelModelItem>> fetchChannelModels(int channelId) async {
    final resp = await _client.get(
      _uri('/api/channels/$channelId/models'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(resp);
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => ChannelModelItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }

  Future<void> addChannelModel({
    required int channelId,
    required String modelName,
    int maxContextTokens = 1000000,
  }) async {
    // Use sync/apply with a single model so backend automatically creates/links
    // the catalog model row and binds it to the channel.
    final resp = await _client.post(
      _uri('/api/models/sync/apply'),
      headers: _headers(),
      body: jsonEncode({
        'channel_id': channelId,
        'models': [
          {
            'upstream_model_name': modelName,
            'model_name': modelName,
            'max_context_tokens': maxContextTokens,
            'enabled': true,
          }
        ],
      }),
    );
    _decodeResponse(resp);
  }

  Future<void> updateChannelModel(
    int id, {
    bool? enabled,
    int? maxContextTokens,
  }) async {
    final resp = await _client.put(
      _uri('/api/channel-models/$id'),
      headers: _headers(),
      body: jsonEncode({
        if (enabled != null) 'enabled': enabled,
        if (maxContextTokens != null) 'max_context_tokens': maxContextTokens,
      }),
    );
    _decodeResponse(resp);
  }

  Future<void> deleteChannelModel(int id) async {
    final resp = await _client.delete(
      _uri('/api/channel-models/$id'),
      headers: _headers(jsonBody: false),
    );
    _decodeResponse(resp);
  }

  Future<List<Map<String, dynamic>>> previewSyncModels(int channelId) async {
    final resp = await _client.post(
      _uri('/api/models/sync/preview'),
      headers: _headers(),
      body: jsonEncode({'channel_id': channelId, 'format': 'auto'}),
    );
    final data = _decodeResponse(resp);
    if (data is Map && data['models'] is List) {
      return (data['models'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    if (data is Map && data['items'] is List) {
      return (data['items'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  Future<void> applySyncModels(
    int channelId,
    List<Map<String, dynamic>> models,
  ) async {
    final resp = await _client.post(
      _uri('/api/models/sync/apply'),
      headers: _headers(),
      body: jsonEncode({'channel_id': channelId, 'models': models}),
    );
    _decodeResponse(resp);
  }

  // ---- Agents CRUD ----

  Future<AgentItem> createAgent({
    required String name,
    required String prompt,
    String defaultModel = '',
    int? userChannelId,
    bool stream = true,
    List<String> skillIds = const [],
    List<String> mcpServerIds = const [],
    List<String> knowledgeBaseIds = const [],
    List<AgentPresetMessage> presetMessages = const [],
  }) async {
    final resp = await _client.post(
      _uri('/api/user/advanced-chat/agents'),
      headers: _headers(),
      body: jsonEncode({
        'name': name,
        'prompt': prompt,
        'default_model': defaultModel,
        if (userChannelId != null && userChannelId > 0)
          'user_channel_id': userChannelId,
        'stream': stream,
        'skill_ids': skillIds,
        'mcp_server_ids': mcpServerIds,
        'knowledge_base_ids': knowledgeBaseIds,
        'preset_messages':
            presetMessages.map((m) => m.toJson()).toList(),
      }),
    );
    final data = _decodeResponse(resp, path: '/api/user/advanced-chat/agents');
    return AgentItem.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<AgentItem> updateAgent(
    String id, {
    required String name,
    required String prompt,
    String defaultModel = '',
    int? userChannelId,
    bool stream = true,
    List<String> skillIds = const [],
    List<String> mcpServerIds = const [],
    List<String> knowledgeBaseIds = const [],
    List<AgentPresetMessage> presetMessages = const [],
  }) async {
    final resp = await _client.put(
      _uri('/api/user/advanced-chat/agents/$id'),
      headers: _headers(),
      body: jsonEncode({
        'name': name,
        'prompt': prompt,
        'default_model': defaultModel,
        if (userChannelId != null && userChannelId > 0)
          'user_channel_id': userChannelId,
        'stream': stream,
        'skill_ids': skillIds,
        'mcp_server_ids': mcpServerIds,
        'knowledge_base_ids': knowledgeBaseIds,
        'preset_messages':
            presetMessages.map((m) => m.toJson()).toList(),
      }),
    );
    final data = _decodeResponse(
      resp,
      path: '/api/user/advanced-chat/agents/$id',
    );
    return AgentItem.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<void> deleteAgent(String id) async {
    final resp = await _client.delete(
      _uri('/api/user/advanced-chat/agents/$id'),
      headers: _headers(jsonBody: false),
    );
    _decodeResponse(resp);
  }

  // ---- Account / session ----

  Future<UserProfileItem> fetchCurrentUser() async {
    final resp = await _client.get(
      _uri('/api/user/me'),
      headers: _headers(jsonBody: false),
    );
    return UserProfileItem.fromJson(
      _asMap(_decodeResponse(resp, path: '/api/user/me')),
    );
  }

  Future<UserProfileItem> updateCurrentUser({
    String? username,
    String? email,
    String? phone,
  }) async {
    final resp = await _client.put(
      _uri('/api/user/me'),
      headers: _headers(),
      body: jsonEncode({
        if (username != null) 'username': username,
        if (email != null) 'email': email,
        if (phone != null) 'phone': phone,
      }),
    );
    return UserProfileItem.fromJson(
      _asMap(_decodeResponse(resp, path: '/api/user/me')),
    );
  }

  Future<void> logout() async {
    try {
      await _client.post(_uri('/api/auth/logout'), headers: _headers());
    } catch (_) {
      // The local session is cleared regardless: a network failure must not
      // keep the user signed in on this device.
    }
    setCookieHeader(null);
  }

  /// Changes the password through whichever method the account supports.
  /// Password login/management routes are optional in a given build, so the
  /// caller reports [VeloceEndpointUnavailableException] as "unsupported".
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    String emailCode = '',
  }) async {
    final resp = await _client.post(
      _uri('/api/user/password/change'),
      headers: _headers(),
      body: jsonEncode({
        'current_password': currentPassword,
        'new_password': newPassword,
        if (emailCode.isNotEmpty) 'email_code': emailCode,
      }),
    );
    _decodeResponse(resp, path: '/api/user/password/change');
  }

  Future<String> sendPasswordEmailCode() async {
    final resp = await _client.post(
      _uri('/api/user/password/email-code'),
      headers: _headers(),
    );
    final data = _decodeResponse(resp, path: '/api/user/password/email-code');
    if (data is Map && data['message'] != null) return data['message'].toString();
    return '验证码已发送';
  }

  // ---- Messages ----

  Future<List<UserMessageItem>> fetchMessages() async {
    final resp = await _client.get(
      _uri('/api/user/messages'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(resp, path: '/api/user/messages');
    if (data is Map && data['messages'] is List) {
      return (data['messages'] as List)
          .whereType<Map>()
          .map((e) => UserMessageItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }

  Future<MessageTypeCatalog> fetchMessageTypes() async {
    final resp = await _client.get(
      _uri('/api/user/messages/types'),
      headers: _headers(jsonBody: false),
    );
    return MessageTypeCatalog.fromJson(
      _asMap(_decodeResponse(resp, path: '/api/user/messages/types')),
    );
  }

  Future<void> setMessagePreference({
    required String plugin,
    String type = '',
    required bool enabled,
  }) async {
    final resp = await _client.post(
      _uri('/api/user/messages/preferences'),
      headers: _headers(),
      body: jsonEncode({'plugin': plugin, 'type': type, 'enabled': enabled}),
    );
    _decodeResponse(resp, path: '/api/user/messages/preferences');
  }

  Future<void> markMessageRead(int id) async {
    final resp = await _client.post(
      _uri('/api/user/messages/read'),
      headers: _headers(),
      body: jsonEncode({'id': id}),
    );
    _decodeResponse(resp, path: '/api/user/messages/read');
  }

  Future<void> deleteMessage(int id) async {
    final resp = await _client.post(
      _uri('/api/user/messages/delete'),
      headers: _headers(),
      body: jsonEncode({'id': id}),
    );
    _decodeResponse(resp, path: '/api/user/messages/delete');
  }

  Future<void> clearMessages() async {
    final resp = await _client.post(
      _uri('/api/user/messages/clear'),
      headers: _headers(),
      body: jsonEncode({}),
    );
    _decodeResponse(resp, path: '/api/user/messages/clear');
  }

  Future<void> sendTestMessage() async {
    final resp = await _client.post(
      _uri('/api/user/messages/test'),
      headers: _headers(),
      body: jsonEncode({'language': 'zh'}),
    );
    _decodeResponse(resp, path: '/api/user/messages/test');
  }

  // ---- Tools ----

  Future<List<RegisteredToolItem>> fetchRegisteredTools() async {
    final resp = await _client.get(
      _uri('/api/tools'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(resp, path: '/api/tools');
    final raw = data is Map ? data['tools'] : null;
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((e) => RegisteredToolItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }

  // ---- Plugin management ----

  Future<({List<ManagedPluginItem> plugins, PluginConfigMeta? configMeta})>
      fetchManagedPluginsWithMeta() async {
    final resp = await _client.get(
      _uri('/api/settings/plugins'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(resp, path: '/api/settings/plugins');
    final raw = data is Map ? data['plugins'] : null;
    final rawMeta = data is Map ? data['configMeta'] : null;
    final plugins = raw is List
        ? raw
            .whereType<Map>()
            .map((e) => ManagedPluginItem.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <ManagedPluginItem>[];
    final configMeta = rawMeta is Map
        ? PluginConfigMeta.fromJson(Map<String, dynamic>.from(rawMeta))
        : null;
    return (plugins: plugins, configMeta: configMeta);
  }

  Future<List<ManagedPluginItem>> fetchManagedPlugins() async {
    final res = await fetchManagedPluginsWithMeta();
    return res.plugins;
  }

  Future<PluginVersionsItem> fetchPluginVersions(String name) async {
    final resp = await _client.get(
      _uri('/api/settings/plugins/versions?name=${Uri.encodeComponent(name)}'),
      headers: _headers(jsonBody: false),
    );
    return PluginVersionsItem.fromJson(_asMap(
      _decodeResponse(resp, path: '/api/settings/plugins/versions'),
    ));
  }

  Future<void> savePluginConfig(
    String name,
    Map<String, dynamic> config,
  ) async {
    final resp = await _client.post(
      _uri('/api/settings/plugins/config'),
      headers: _headers(),
      body: jsonEncode({'name': name, 'config': config}),
    );
    _decodeResponse(resp, path: '/api/settings/plugins/config');
  }

  Future<void> installPlugin({
    required String name,
    String version = 'latest',
  }) async {
    final resp = await _client.post(
      _uri('/api/settings/plugins/install'),
      headers: _headers(),
      body: jsonEncode({'name': name, 'version': version}),
    );
    _decodeResponse(resp, path: '/api/settings/plugins/install');
  }

  Future<void> pluginAction({
    required String name,
    required String action,
    Map<String, dynamic>? config,
  }) async {
    final resp = await _client.post(
      _uri('/api/settings/plugins/action'),
      headers: _headers(),
      body: jsonEncode({
        'name': name,
        'action': action,
        if (config != null) 'config': config,
      }),
    );
    _decodeResponse(resp, path: '/api/settings/plugins/action');
  }

  // ---- Usage statistics ----

  Future<UsageStatisticsItem> fetchUsageStatistics({
    required String from,
    required String to,
  }) async {
    final resp = await _client.get(
      _uri('/api/user/usage/statistics?from=$from&to=$to'),
      headers: _headers(jsonBody: false),
    );
    return UsageStatisticsItem.fromJson(_asMap(
      _decodeResponse(resp, path: '/api/user/usage/statistics'),
    ));
  }

  // ---- Build information ----

  Future<ServerInfoItem> fetchServerInfo() async {
    final resp = await _client.get(
      _uri('/api/public/settings'),
      headers: _headers(jsonBody: false),
    );
    return ServerInfoItem.fromJson(
      _asMap(_decodeResponse(resp, path: '/api/public/settings')),
    );
  }

  /// Advanced-chat per-user assistant preferences (title model, approval agent).
  Future<Map<String, dynamic>> fetchUserChatSettings() async {
    final resp = await _client.get(
      _uri('/api/user/advanced-chat/settings'),
      headers: _headers(jsonBody: false),
    );
    return _asMap(
      _decodeResponse(resp, path: '/api/user/advanced-chat/settings'),
    );
  }

  Future<void> updateUserChatSettings(Map<String, dynamic> patch) async {
    final resp = await _client.put(
      _uri('/api/user/advanced-chat/settings'),
      headers: _headers(),
      body: jsonEncode(patch),
    );
    _decodeResponse(resp, path: '/api/user/advanced-chat/settings');
  }

  /// Public auth headers for image loading (`Image.network`) and extensions.
  Map<String, String> authHeaders({bool jsonBody = false}) =>
      _headers(jsonBody: jsonBody);

  String fileDownloadUrl(String fileId) =>
      '$baseUrl/api/user/advanced-chat/files/${Uri.encodeComponent(fileId)}/download';

  Future<dynamic> getJson(String path) async {
    final resp = await _client.get(
      _uri(path),
      headers: _headers(jsonBody: false),
    );
    return _decodeResponse(resp, path: path);
  }

  Future<dynamic> postJson(String path, [Object? body]) async {
    final resp = await _client.post(
      _uri(path),
      headers: _headers(jsonBody: body != null),
      body: body != null ? jsonEncode(body) : null,
    );
    return _decodeResponse(resp, path: path);
  }

  Future<dynamic> putJson(String path, [Object? body]) async {
    final resp = await _client.put(
      _uri(path),
      headers: _headers(jsonBody: body != null),
      body: body != null ? jsonEncode(body) : null,
    );
    return _decodeResponse(resp, path: path);
  }

  Future<dynamic> patchJson(String path, [Object? body]) async {
    final resp = await _client.patch(
      _uri(path),
      headers: _headers(jsonBody: body != null),
      body: body != null ? jsonEncode(body) : null,
    );
    return _decodeResponse(resp, path: path);
  }

  Future<dynamic> deleteJson(String path, [Object? body]) async {
    if (body == null) {
      final resp = await _client.delete(
        _uri(path),
        headers: _headers(jsonBody: false),
      );
      return _decodeResponse(resp, path: path);
    }
    final req = http.Request('DELETE', _uri(path));
    req.headers.addAll(_headers(jsonBody: true));
    req.body = jsonEncode(body);
    final streamed = await _client.send(req);
    final resp = await http.Response.fromStream(streamed);
    return _decodeResponse(resp, path: path);
  }

  Future<dynamic> postMultipartFile(
    String path, {
    required String fieldName,
    required List<int> bytes,
    required String filename,
    Map<String, String>? fields,
  }) async {
    final req = http.MultipartRequest('POST', _uri(path));
    final h = _headers(jsonBody: false);
    req.headers.addAll(h);
    if (fields != null) req.fields.addAll(fields);
    req.files.add(http.MultipartFile.fromBytes(
      fieldName,
      bytes,
      filename: filename,
    ));
    final streamed = await _client.send(req);
    final resp = await http.Response.fromStream(streamed);
    return _decodeResponse(resp, path: path);
  }

  /// Generic SSE POST stream parser (used by Side-Ask and other SSE routes).
  Stream<({String event, Map<String, dynamic> data})> streamSsePost(
    String path,
    Map<String, dynamic> body,
  ) async* {
    final req = http.Request('POST', _uri(path));
    req.headers.addAll(_headers(jsonBody: true));
    req.headers['Accept'] = 'text/event-stream';
    req.body = jsonEncode(body);
    final resp = await _client.send(req);
    _captureCookies(resp);
    if (resp.statusCode == 401) {
      throw VeloceAuthRequiredException();
    }
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      final raw = await resp.stream.bytesToString();
      throw Exception('HTTP ${resp.statusCode}: $raw');
    }
    final ct = (resp.headers['content-type'] ?? '').toLowerCase();
    if (!ct.contains('text/event-stream')) {
      final raw = await resp.stream.bytesToString();
      final decoded = raw.trim().isNotEmpty ? jsonDecode(raw) : <String, dynamic>{};
      yield (event: 'done', data: _asMap(decoded));
      return;
    }

    String currentEvent = 'message';
    final dataLines = <String>[];
    await for (final line
        in resp.stream.transform(utf8.decoder).transform(const LineSplitter())) {
      if (line.isEmpty) {
        if (dataLines.isNotEmpty) {
          final rawData = dataLines.join('\n').trim();
          dataLines.clear();
          if (rawData.isNotEmpty && rawData != '[DONE]') {
            try {
              final decoded = jsonDecode(rawData);
              yield (event: currentEvent, data: _asMap(decoded));
            } catch (_) {
              yield (event: currentEvent, data: {'raw': rawData});
            }
          }
        }
        currentEvent = 'message';
        continue;
      }
      if (line.startsWith('event:')) {
        currentEvent = line.substring(6).trim();
      } else if (line.startsWith('data:')) {
        dataLines.add(line.substring(5).trimLeft());
      }
    }
    if (dataLines.isNotEmpty) {
      final rawData = dataLines.join('\n').trim();
      if (rawData.isNotEmpty && rawData != '[DONE]') {
        try {
          yield (event: currentEvent, data: _asMap(jsonDecode(rawData)));
        } catch (_) {}
      }
    }
  }

  void dispose() {
    _client.close();
  }
}
