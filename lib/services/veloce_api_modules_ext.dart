import 'dart:convert';

import '../models/settings_models.dart';
import 'veloce_api_client.dart';

/// Typed API extensions for Phase 3 & Phase 4 modules:
/// Knowledge, Skills, MCP, Memory, File Library, Image Studio, Scheduler,
/// Delivery, Community, Auth/Users/Identities/Passkeys/Avatar, Connector/Devices,
/// Message Channels, Billing, Market, External Plugins, System/Global Chat, Guide.
extension VeloceModulesApiExt on VeloceApiClient {
  Map<String, dynamic> _m(dynamic d) =>
      d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};

  List<Map<String, dynamic>> _list(dynamic d, [String? key]) {
    final raw = (key != null && d is Map) ? d[key] : d;
    if (raw is List) {
      return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return const [];
  }

  // ---- Knowledge Bases ----

  Future<List<Map<String, dynamic>>> fetchKnowledgeBaseDetails() async =>
      _list(await getJson('/api/user/advanced-chat/knowledge-bases'),
          'knowledge_bases');

  Future<Map<String, dynamic>> createKnowledgeBase({
    required String name,
    String description = '',
    String embeddingModelName = '',
    int? embeddingUserChannelId,
  }) async =>
      _m(await postJson('/api/user/advanced-chat/knowledge-bases', {
        'name': name,
        'description': description,
        if (embeddingModelName.isNotEmpty)
          'embedding_model_name': embeddingModelName,
        if (embeddingUserChannelId != null && embeddingUserChannelId > 0)
          'embedding_user_channel_id': embeddingUserChannelId,
      }));

  Future<void> updateKnowledgeBase(
    String id, {
    required String name,
    required String description,
  }) async {
    await putJson(
      '/api/user/advanced-chat/knowledge-bases/${Uri.encodeComponent(id)}',
      {'name': name, 'description': description},
    );
  }

  Future<void> deleteKnowledgeBase(String id) async {
    await deleteJson(
      '/api/user/advanced-chat/knowledge-bases/${Uri.encodeComponent(id)}',
    );
  }

  Future<Map<String, dynamic>> vectorizeKnowledgeBase(String id) async =>
      _m(await postJson(
        '/api/user/advanced-chat/knowledge-bases/${Uri.encodeComponent(id)}/vectorize',
      ));

  Future<List<Map<String, dynamic>>> searchKnowledgeBase(
    String id,
    String query,
  ) async =>
      _list(await postJson(
        '/api/user/advanced-chat/knowledge-bases/${Uri.encodeComponent(id)}/search',
        {'query': query},
      ));

  Future<List<Map<String, dynamic>>> fetchKnowledgeDocuments(String kbId) async =>
      _list(
        await getJson(
          '/api/user/advanced-chat/knowledge-bases/${Uri.encodeComponent(kbId)}/documents',
        ),
        'documents',
      );

  Future<Map<String, dynamic>> createKnowledgeTextDocument(
    String kbId, {
    required String name,
    required String content,
  }) async =>
      _m(await postJson(
        '/api/user/advanced-chat/knowledge-bases/${Uri.encodeComponent(kbId)}/documents/text',
        {'name': name, 'content': content},
      ));

  Future<Map<String, dynamic>> fetchKnowledgeDocumentContent(
    String kbId,
    String docId,
  ) async =>
      _m(await getJson(
        '/api/user/advanced-chat/knowledge-bases/${Uri.encodeComponent(kbId)}/documents/${Uri.encodeComponent(docId)}/content',
      ));

  Future<void> updateKnowledgeDocumentContent(
    String kbId,
    String docId, {
    required String content,
    String? name,
  }) async {
    await putJson(
      '/api/user/advanced-chat/knowledge-bases/${Uri.encodeComponent(kbId)}/documents/${Uri.encodeComponent(docId)}/content',
      {'content': content, if (name != null) 'name': name},
    );
  }

  Future<void> deleteKnowledgeDocument(String kbId, String docId) async {
    await deleteJson(
      '/api/user/advanced-chat/knowledge-bases/${Uri.encodeComponent(kbId)}/documents/${Uri.encodeComponent(docId)}',
    );
  }

  // ---- Skills ----

  Future<List<Map<String, dynamic>>> fetchSkillDetails() async =>
      _list(await getJson('/api/user/advanced-chat/skills'));

  Future<Map<String, dynamic>> createSkill({
    required String name,
    String description = '',
    String content = '',
    bool enabled = true,
  }) async =>
      _m(await postJson('/api/user/advanced-chat/skills', {
        'name': name,
        'description': description,
        'content': content,
        'enabled': enabled,
      }));

  Future<Map<String, dynamic>> fetchSkillContent(String id) async =>
      _m(await getJson(
        '/api/user/advanced-chat/skills/${Uri.encodeComponent(id)}/content',
      ));

  Future<void> updateSkill(
    String id, {
    String? name,
    String? description,
    String? content,
    bool? enabled,
  }) async {
    await putJson(
      '/api/user/advanced-chat/skills/${Uri.encodeComponent(id)}',
      {
        if (name != null) 'name': name,
        if (description != null) 'description': description,
        if (content != null) 'content': content,
        if (enabled != null) 'enabled': enabled,
      },
    );
  }

  Future<void> deleteSkill(String id) async {
    await deleteJson(
      '/api/user/advanced-chat/skills/${Uri.encodeComponent(id)}',
    );
  }

  Future<List<Map<String, dynamic>>> fetchSkillPackages() async =>
      _list(await getJson('/api/user/advanced-chat/skill-packages'));

  Future<void> uploadSkillPackage({
    required String name,
    required List<int> bytes,
  }) async {
    await postJson('/api/user/advanced-chat/skill-packages', {
      'name': name,
      'base64': base64Encode(bytes),
    });
  }

  Future<void> deleteSkillPackage(String id) async {
    await deleteJson(
      '/api/user/advanced-chat/skill-packages/${Uri.encodeComponent(id)}',
    );
  }

  Future<void> refreshWorkspaceSkills() async {
    await postJson('/api/user/advanced-chat/workspace-skills/refresh');
  }

  // ---- MCP Servers ----

  Future<List<Map<String, dynamic>>> fetchMcpServerDetails() async =>
      _list(await getJson('/api/user/advanced-chat/mcp-servers'));

  Future<List<Map<String, dynamic>>> upsertMcpServers(
    List<Map<String, dynamic>> servers,
  ) async =>
      _list(await putJson(
        '/api/user/advanced-chat/mcp-servers',
        {'servers': servers},
      ));

  Future<void> deleteMcpServer(String id) async {
    await deleteJson(
      '/api/user/advanced-chat/mcp-servers/${Uri.encodeComponent(id)}',
    );
  }

  // ---- Memories ----

  Future<List<Map<String, dynamic>>> fetchMemories() async =>
      _list(await getJson('/api/user/advanced-chat/memories'), 'memories');

  Future<Map<String, dynamic>> fetchMemoryDetail(String id) async =>
      _m(await getJson(
        '/api/user/advanced-chat/memories/${Uri.encodeComponent(id)}',
      ));

  Future<Map<String, dynamic>> createMemory({
    required String title,
    required String content,
    String kind = 'facts',
    String scope = 'global',
    String? agentId,
    bool enabled = true,
  }) async =>
      _m(await postJson('/api/user/advanced-chat/memories', {
        'title': title,
        'content': content,
        'kind': kind,
        'scope': scope,
        if (agentId != null && agentId.isNotEmpty) 'agent_id': agentId,
        'enabled': enabled,
      }));

  Future<void> updateMemory(
    String id, {
    String? title,
    String? content,
    String? kind,
    String? scope,
    bool? enabled,
  }) async {
    await patchJson(
      '/api/user/advanced-chat/memories/${Uri.encodeComponent(id)}',
      {
        if (title != null) 'title': title,
        if (content != null) 'content': content,
        if (kind != null) 'kind': kind,
        if (scope != null) 'scope': scope,
        if (enabled != null) 'enabled': enabled,
      },
    );
  }

  Future<void> deleteMemory(String id) async {
    await deleteJson(
      '/api/user/advanced-chat/memories/${Uri.encodeComponent(id)}',
    );
  }

  // ---- File Library ----

  Future<List<Map<String, dynamic>>> fetchFileLibrary() async =>
      _list(await getJson('/api/user/advanced-chat/files'), 'files');

  Future<Map<String, dynamic>> fetchLibraryFileContent(String id) async =>
      _m(await getJson(
        '/api/user/advanced-chat/files/${Uri.encodeComponent(id)}/content?max=60000',
      ));

  Future<void> saveLibraryFileContent(String id, String text) async {
    await putJson(
      '/api/user/advanced-chat/files/${Uri.encodeComponent(id)}/content',
      {'text': text},
    );
  }

  Future<void> deleteLibraryFile(String id) async {
    await deleteJson(
      '/api/user/advanced-chat/files/${Uri.encodeComponent(id)}',
    );
  }

  // ---- Image Studio ----

  Future<List<Map<String, dynamic>>> fetchImageTasks() async =>
      _list(await getJson('/api/image/tasks'), 'tasks');

  Future<Map<String, dynamic>> createImageTask({
    required String prompt,
    required String model,
    int? channelId,
    String negativePrompt = '',
    String size = '1024x1024',
    int count = 1,
    String referenceFileId = '',
  }) async =>
      _m(await postJson('/api/image/tasks', {
        'prompt': prompt,
        'model': model,
        if (channelId != null && channelId > 0) 'channelId': channelId,
        if (negativePrompt.isNotEmpty) 'negativePrompt': negativePrompt,
        if (size.isNotEmpty) 'size': size,
        'count': count,
        if (referenceFileId.isNotEmpty) 'referenceFileId': referenceFileId,
      }));

  Future<void> deleteImageTask(String id) async {
    await deleteJson('/api/image/tasks/${Uri.encodeComponent(id)}');
  }

  // ---- Scheduler & Delivery ----

  Future<List<Map<String, dynamic>>> fetchScheduledTasks() async =>
      _list(await getJson('/api/user/advanced-chat/scheduled-tasks'));

  Future<Map<String, dynamic>> createScheduledTask(
          Map<String, dynamic> body) async =>
      _m(await postJson('/api/user/advanced-chat/scheduled-tasks', body));

  Future<void> updateScheduledTask(String id, Map<String, dynamic> body) async {
    await putJson(
      '/api/user/advanced-chat/scheduled-tasks/${Uri.encodeComponent(id)}',
      body,
    );
  }

  Future<void> deleteScheduledTask(String id) async {
    await deleteJson(
      '/api/user/advanced-chat/scheduled-tasks/${Uri.encodeComponent(id)}',
    );
  }

  Future<void> runScheduledTaskNow(String id) async {
    await postJson(
      '/api/user/advanced-chat/scheduled-tasks/${Uri.encodeComponent(id)}/run',
    );
  }

  Future<List<Map<String, dynamic>>> fetchScheduledTaskRuns(String id) async =>
      _list(await getJson(
        '/api/user/advanced-chat/scheduled-tasks/${Uri.encodeComponent(id)}/runs',
      ));

  Future<List<Map<String, dynamic>>> fetchDeliveries() async =>
      _list(await getJson('/api/user/advanced-chat/deliveries'));

  Future<Map<String, dynamic>> createDelivery(Map<String, dynamic> body) async =>
      _m(await postJson('/api/user/advanced-chat/deliveries', body));

  Future<void> updateDelivery(String id, Map<String, dynamic> body) async {
    await putJson(
      '/api/user/advanced-chat/deliveries/${Uri.encodeComponent(id)}',
      body,
    );
  }

  Future<void> deleteDelivery(String id) async {
    await deleteJson(
      '/api/user/advanced-chat/deliveries/${Uri.encodeComponent(id)}',
    );
  }

  // ---- Community ----

  Future<List<Map<String, dynamic>>> fetchCommunityItems(
    String kind, {
    String query = '',
  }) async {
    final q = query.trim().isNotEmpty
        ? '?q=${Uri.encodeComponent(query.trim())}&limit=40'
        : '?limit=40';
    final data = await getJson('/api/community/$kind$q');
    if (data is List) return _list(data);
    if (data is Map) {
      for (final k in ['items', 'data', kind.replaceAll('-', '_'), 'results']) {
        if (data[k] is List) return _list(data, k);
      }
    }
    return const [];
  }

  Future<void> importCommunityKnowledgeBase(String id) async {
    await postJson(
      '/api/user/advanced-chat/community/knowledge-bases/${Uri.encodeComponent(id)}/import',
    );
  }

  Future<void> importCommunitySkill(String id) async {
    await postJson(
      '/api/user/advanced-chat/community/skills/${Uri.encodeComponent(id)}/import',
    );
  }

  // ---- Auth / Account / Admin Users / Devices / Channels / Billing / Market / System / Guide ----

  Future<Map<String, dynamic>> registerUser({
    required String username,
    required String email,
    required String password,
  }) async =>
      _m(await postJson('/auth/password/register', {
        'username': username,
        'email': email,
        'password': password,
      }));

  Future<Map<String, dynamic>> uploadUserAvatar({
    required List<int> bytes,
    required String filename,
  }) async =>
      _m(await postMultipartFile(
        '/api/user/avatar',
        fieldName: 'file',
        bytes: bytes,
        filename: filename,
      ));

  Future<List<Map<String, dynamic>>> fetchExternalIdentities() async =>
      _list(await getJson('/api/auth/identities'), 'identities');

  Future<void> unbindExternalIdentity(String identityId) async {
    await postJson('/api/auth/identities/unbind', {'identityId': identityId});
  }

  Future<List<Map<String, dynamic>>> fetchPasskeys() async =>
      _list(await getJson('/api/user/passkeys'));

  Future<void> deletePasskey(String id) async {
    await deleteJson('/api/user/passkeys/${Uri.encodeComponent(id)}');
  }

  Future<List<Map<String, dynamic>>> fetchAdminUsers({String query = ''}) async {
    final q = query.trim().isNotEmpty
        ? '?query=${Uri.encodeComponent(query.trim())}'
        : '';
    return _list(await getJson('/api/auth/users$q'), 'users');
  }

  Future<void> createAdminUser(Map<String, dynamic> body) async {
    await postJson('/api/auth/users', body);
  }

  Future<void> updateAdminUser(Map<String, dynamic> body) async {
    await postJson('/api/auth/users/update', body);
  }

  Future<void> deleteAdminUser(dynamic id) async {
    await postJson('/api/auth/users/delete', {'id': id});
  }

  // Devices & Connector Credentials
  Future<List<Map<String, dynamic>>> fetchDeviceDetails() async =>
      _list(await getJson('/api/user/advanced-chat/devices'));

  Future<Map<String, dynamic>> createDeviceToken({
    required String name,
    String remark = '',
  }) async =>
      _m(await postJson('/api/user/advanced-chat/devices/token', {
        'name': name,
        if (remark.isNotEmpty) 'remark': remark,
      }));

  Future<Map<String, dynamic>> rotateDeviceToken(String id) async =>
      _m(await postJson(
        '/api/user/advanced-chat/devices/${Uri.encodeComponent(id)}/token',
      ));

  Future<void> deleteDevice(String id) async {
    await deleteJson(
      '/api/user/advanced-chat/devices/${Uri.encodeComponent(id)}',
    );
  }

  Future<List<Map<String, dynamic>>> fetchDeviceTasks(String id) async =>
      _list(await getJson(
        '/api/user/advanced-chat/devices/${Uri.encodeComponent(id)}/tasks',
      ));

  Future<List<Map<String, dynamic>>> fetchConnectorCredentials() async =>
      _list(await getJson('/api/user/advanced-chat/connector-credentials'));

  Future<void> createConnectorCredential(Map<String, dynamic> body) async {
    await postJson('/api/user/advanced-chat/connector-credentials', body);
  }

  Future<void> updateConnectorCredential(
      String id, Map<String, dynamic> body) async {
    await putJson(
      '/api/user/advanced-chat/connector-credentials/${Uri.encodeComponent(id)}',
      body,
    );
  }

  Future<void> deleteConnectorCredential(String id) async {
    await deleteJson(
      '/api/user/advanced-chat/connector-credentials/${Uri.encodeComponent(id)}',
    );
  }

  // Message Channels
  Future<Map<String, dynamic>> fetchMessageChannelSettings() async =>
      _m(await getJson('/api/user/message-channels/settings'));

  Future<List<Map<String, dynamic>>> fetchMessageChannels() async =>
      _list(await getJson('/api/user/message-channels'));

  Future<void> createMessageChannel(Map<String, dynamic> body) async {
    await postJson('/api/user/message-channels', body);
  }

  Future<void> updateMessageChannel(String id, Map<String, dynamic> body) async {
    await putJson(
      '/api/user/message-channels/${Uri.encodeComponent(id)}',
      body,
    );
  }

  Future<void> toggleMessageChannel(String id, bool enable) async {
    await postJson(
      '/api/user/message-channels/${Uri.encodeComponent(id)}/${enable ? "enable" : "disable"}',
    );
  }

  Future<void> deleteMessageChannel(String id) async {
    await deleteJson('/api/user/message-channels/${Uri.encodeComponent(id)}');
  }

  // Billing
  Future<Map<String, dynamic>> fetchModelPrices() async =>
      _m(await getJson('/api/billing/model-prices'));

  Future<void> saveModelPrice(Map<String, dynamic> body) async {
    await postJson('/api/billing/model-prices', body);
  }

  Future<Map<String, dynamic>> fetchUserQuotas() async =>
      _m(await getJson('/api/billing/quotas'));

  Future<void> saveUserQuota(Map<String, dynamic> body) async {
    await postJson('/api/billing/quotas', body);
  }

  // Market & External Plugins
  Future<Map<String, dynamic>> fetchMarketPackages() async =>
      _m(await getJson('/api/market/packages'));

  Future<Map<String, dynamic>> fetchMarketPackageDetail(String name) async =>
      _m(await getJson(
        '/api/market/package?name=${Uri.encodeComponent(name)}',
      ));

  Future<void> marketPackageAction(String name, String action) async {
    await postJson('/api/market/package/action', {
      'name': name,
      'action': action,
    });
  }

  Future<List<Map<String, dynamic>>> fetchExternalMarketplaces() async =>
      _list(await getJson('/api/user/external-plugin/marketplaces'),
          'marketplaces');

  Future<void> addExternalMarketplace(String url) async {
    await postJson('/api/user/external-plugin/marketplaces', {'url': url});
  }

  Future<void> syncExternalMarketplace(String id) async {
    await postJson(
      '/api/user/external-plugin/marketplaces/${Uri.encodeComponent(id)}/sync',
    );
  }

  Future<void> deleteExternalMarketplace(String id) async {
    await deleteJson(
      '/api/user/external-plugin/marketplaces/${Uri.encodeComponent(id)}',
    );
  }

  Future<List<Map<String, dynamic>>> fetchExternalPlugins() async =>
      _list(await getJson('/api/user/external-plugin/plugins'), 'plugins');

  Future<void> setExternalPluginState(
    String id, {
    bool? installed,
    bool? enabled,
  }) async {
    await postJson(
      '/api/user/external-plugin/plugins/${Uri.encodeComponent(id)}',
      {
        if (installed != null) 'installed': installed,
        if (enabled != null) 'enabled': enabled,
      },
    );
  }

  // System Settings & Guide
  Future<Map<String, dynamic>> fetchSystemSettings() async =>
      _m(await getJson('/api/settings'));

  Future<void> updateSystemSettings(Map<String, dynamic> body) async {
    await putJson('/api/settings', body);
  }

  Future<List<Map<String, dynamic>>> fetchGuideSteps() async =>
      _list(await getJson('/api/guide/steps'), 'steps');

  // Update Checker (Web backend)
  Future<List<PluginUpdateInfo>> checkPluginUpdatesViaBackend(
    List<String> names,
  ) async {
    final data = _m(await postJson('/api/user/update-checker/check', {
      'names': names,
    }));
    final raw = data['plugins'];
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((e) => PluginUpdateInfo.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }
}
