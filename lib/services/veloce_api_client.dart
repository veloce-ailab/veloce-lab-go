import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/chat_models.dart';

class VeloceAuthRequiredException implements Exception {
  final String message;
  VeloceAuthRequiredException([this.message = '需要登录后访问 Veloce Lab API']);

  @override
  String toString() => message;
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

  dynamic _decodeResponse(http.Response resp) {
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
    return jsonDecode(text);
  }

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

  Future<List<ChatSessionItem>> fetchSessions() async {
    final resp = await _client.get(
      _uri('/api/user/advanced-chat/sessions'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(resp);
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => ChatSessionItem.fromJson(Map<String, dynamic>.from(e)))
          .where((s) => !s.archived)
          .toList();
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
    final data = _decodeResponse(resp);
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
      }),
    );
    final data = _decodeResponse(resp);
    return AgentItem.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<AgentItem> updateAgent(
    String id, {
    required String name,
    required String prompt,
    String defaultModel = '',
    int? userChannelId,
    bool stream = true,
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
      }),
    );
    final data = _decodeResponse(resp);
    return AgentItem.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<void> deleteAgent(String id) async {
    final resp = await _client.delete(
      _uri('/api/user/advanced-chat/agents/$id'),
      headers: _headers(jsonBody: false),
    );
    _decodeResponse(resp);
  }

  void dispose() {
    _client.close();
  }
}
