// Data models for Phase 1 & 2 features:
// - Runtype (Goal / Plan mode)
// - Session Tasks & Ask-User prompt
// - Generated Files & File Diffs
// - Workspace Explorer
// - Git Source Control
// - Side-Ask
// - Execution Timeline
// - Remote Connector Terminal
// - SSH Connections
// - Quota Monitor

class RuntypeState {
  final String mode; // 'chat' | 'plan'
  final String goal;
  final bool goalDone;
  final String plan;
  final String planSummary;
  final String pendingPlan;
  final String pendingSummary;
  final int continuations;
  final int continuationLimit;
  final String? deferredRunPrompt;

  const RuntypeState({
    this.mode = 'chat',
    this.goal = '',
    this.goalDone = false,
    this.plan = '',
    this.planSummary = '',
    this.pendingPlan = '',
    this.pendingSummary = '',
    this.continuations = 0,
    this.continuationLimit = 0,
    this.deferredRunPrompt,
  });

  bool get isPlanMode => mode == 'plan';
  bool get hasGoal => goal.trim().isNotEmpty;
  bool get hasPendingPlan => pendingPlan.trim().isNotEmpty;
  bool get hasApprovedPlan => plan.trim().isNotEmpty;

  factory RuntypeState.fromJson(Map<String, dynamic> json) {
    String? deferred;
    if (json['run'] is Map && (json['run'] as Map)['prompt'] != null) {
      deferred = (json['run'] as Map)['prompt'].toString();
    }
    return RuntypeState(
      mode: (json['mode'] ?? 'chat').toString(),
      goal: (json['goal'] ?? '').toString(),
      goalDone: json['goalDone'] == true || json['goal_done'] == true,
      plan: (json['plan'] ?? '').toString(),
      planSummary: (json['planSummary'] ?? json['plan_summary'] ?? '').toString(),
      pendingPlan: (json['pendingPlan'] ?? json['pending_plan'] ?? '').toString(),
      pendingSummary:
          (json['pendingSummary'] ?? json['pending_summary'] ?? '').toString(),
      continuations: (json['continuations'] as num?)?.toInt() ?? 0,
      continuationLimit:
          (json['continuationLimit'] ?? json['continuation_limit'] as num?)
                  ?.toInt() ??
              0,
      deferredRunPrompt: deferred,
    );
  }
}

class SessionTaskItem {
  final String id;
  final String sessionId;
  final int position;
  final String title;
  final String description;
  final String status; // pending | in_progress | completed | skipped
  final String note;

  const SessionTaskItem({
    required this.id,
    this.sessionId = '',
    this.position = 0,
    required this.title,
    this.description = '',
    this.status = 'pending',
    this.note = '',
  });

  factory SessionTaskItem.fromJson(Map<String, dynamic> json) {
    return SessionTaskItem(
      id: (json['id'] ?? '').toString(),
      sessionId: (json['session_id'] ?? '').toString(),
      position: (json['position'] as num?)?.toInt() ?? 0,
      title: (json['title'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      status: (json['status'] ?? 'pending').toString(),
      note: (json['note'] ?? '').toString(),
    );
  }
}

class AskUserOption {
  final String label;
  final String description;

  const AskUserOption({required this.label, this.description = ''});

  factory AskUserOption.fromJson(Map<String, dynamic> json) {
    return AskUserOption(
      label: (json['label'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
    );
  }
}

class AskUserPrompt {
  final String question;
  final List<AskUserOption> options;
  final bool allowCustom;
  final bool multiSelect;
  final String note;

  const AskUserPrompt({
    required this.question,
    this.options = const [],
    this.allowCustom = true,
    this.multiSelect = false,
    this.note = '',
  });

  factory AskUserPrompt.fromJson(Map<String, dynamic> json) {
    final rawOpts = json['options'];
    final opts = <AskUserOption>[];
    if (rawOpts is List) {
      for (final o in rawOpts) {
        if (o is Map) {
          final parsed = AskUserOption.fromJson(Map<String, dynamic>.from(o));
          if (parsed.label.isNotEmpty) opts.add(parsed);
        } else if (o is String && o.trim().isNotEmpty) {
          opts.add(AskUserOption(label: o.trim()));
        }
      }
    }
    return AskUserPrompt(
      question: (json['question'] ?? '').toString(),
      options: opts,
      allowCustom: json['allow_custom'] != false,
      multiSelect: json['multi_select'] == true,
      note: (json['note'] ?? '').toString(),
    );
  }
}

class GeneratedFileItem {
  final String path;
  final String name;
  final String description;

  const GeneratedFileItem({
    required this.path,
    required this.name,
    this.description = '',
  });
}

class ExplorerEntry {
  final String name;
  final String path;
  final String type; // 'file' | 'directory'
  final int size;

  const ExplorerEntry({
    required this.name,
    required this.path,
    required this.type,
    this.size = 0,
  });

  bool get isDirectory => type == 'directory';

  factory ExplorerEntry.fromJson(Map<String, dynamic> json) {
    return ExplorerEntry(
      name: (json['name'] ?? '').toString(),
      path: (json['path'] ?? '').toString(),
      type: (json['type'] ?? 'file').toString(),
      size: (json['size'] as num?)?.toInt() ?? 0,
    );
  }
}

class GitFileChange {
  final String path;
  final String status;
  final String stagedStatus;
  final String worktreeStatus;
  final bool staged;
  final bool unstaged;
  final int additions;
  final int deletions;
  final String diff;
  final String stagedDiff;

  const GitFileChange({
    required this.path,
    this.status = '',
    this.stagedStatus = '',
    this.worktreeStatus = '',
    this.staged = false,
    this.unstaged = false,
    this.additions = 0,
    this.deletions = 0,
    this.diff = '',
    this.stagedDiff = '',
  });

  factory GitFileChange.fromJson(Map<String, dynamic> json) {
    return GitFileChange(
      path: (json['path'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
      stagedStatus: (json['staged_status'] ?? '').toString(),
      worktreeStatus: (json['worktree_status'] ?? '').toString(),
      staged: json['staged'] == true,
      unstaged: json['unstaged'] == true,
      additions: (json['additions'] as num?)?.toInt() ?? 0,
      deletions: (json['deletions'] as num?)?.toInt() ?? 0,
      diff: (json['diff'] ?? '').toString(),
      stagedDiff: (json['staged_diff'] ?? '').toString(),
    );
  }
}

class GitCommitItem {
  final String hash;
  final String shortHash;
  final List<String> parents;
  final String subject;
  final String author;
  final String date;
  final List<String> refs;
  final bool isHead;
  final bool isOutgoing;

  const GitCommitItem({
    required this.hash,
    this.shortHash = '',
    this.parents = const [],
    this.subject = '',
    this.author = '',
    this.date = '',
    this.refs = const [],
    this.isHead = false,
    this.isOutgoing = false,
  });

  factory GitCommitItem.fromJson(Map<String, dynamic> json) {
    return GitCommitItem(
      hash: (json['hash'] ?? '').toString(),
      shortHash: (json['short_hash'] ?? '').toString(),
      parents: (json['parents'] is List)
          ? (json['parents'] as List).map((e) => e.toString()).toList()
          : const [],
      subject: (json['subject'] ?? '').toString(),
      author: (json['author'] ?? '').toString(),
      date: (json['date'] ?? '').toString(),
      refs: (json['refs'] is List)
          ? (json['refs'] as List).map((e) => e.toString()).toList()
          : const [],
      isHead: json['is_head'] == true,
      isOutgoing: json['is_outgoing'] == true,
    );
  }
}

class GitStatusData {
  final String currentBranch;
  final String compareBranch;
  final List<String> branches;
  final int ahead;
  final int behind;
  final int changedFiles;
  final int additions;
  final int deletions;
  final bool clean;
  final List<GitFileChange> files;
  final List<GitCommitItem> commits;

  const GitStatusData({
    this.currentBranch = '',
    this.compareBranch = '',
    this.branches = const [],
    this.ahead = 0,
    this.behind = 0,
    this.changedFiles = 0,
    this.additions = 0,
    this.deletions = 0,
    this.clean = true,
    this.files = const [],
    this.commits = const [],
  });

  factory GitStatusData.fromJson(Map<String, dynamic> json) {
    return GitStatusData(
      currentBranch: (json['current_branch'] ?? '').toString(),
      compareBranch: (json['compare_branch'] ?? '').toString(),
      branches: (json['branches'] is List)
          ? (json['branches'] as List).map((e) => e.toString()).toList()
          : const [],
      ahead: (json['ahead'] as num?)?.toInt() ?? 0,
      behind: (json['behind'] as num?)?.toInt() ?? 0,
      changedFiles: (json['changed_files'] as num?)?.toInt() ?? 0,
      additions: (json['additions'] as num?)?.toInt() ?? 0,
      deletions: (json['deletions'] as num?)?.toInt() ?? 0,
      clean: json['clean'] == true,
      files: (json['files'] is List)
          ? (json['files'] as List)
              .whereType<Map>()
              .map((e) => GitFileChange.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
      commits: (json['commits'] is List)
          ? (json['commits'] as List)
              .whereType<Map>()
              .map((e) => GitCommitItem.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
    );
  }
}

class SideAskStatusSnapshot {
  final String sessionId;
  final String title;
  final String modelName;
  final String runStatus;
  final int messageCount;
  final int elapsedMs;
  final String latestActivity;

  const SideAskStatusSnapshot({
    this.sessionId = '',
    this.title = '',
    this.modelName = '',
    this.runStatus = 'idle',
    this.messageCount = 0,
    this.elapsedMs = 0,
    this.latestActivity = '',
  });

  factory SideAskStatusSnapshot.fromJson(Map<String, dynamic> json) {
    return SideAskStatusSnapshot(
      sessionId: (json['session_id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      modelName: (json['model_name'] ?? '').toString(),
      runStatus: (json['run_status'] ?? 'idle').toString(),
      messageCount: (json['message_count'] as num?)?.toInt() ?? 0,
      elapsedMs: (json['elapsed_ms'] as num?)?.toInt() ?? 0,
      latestActivity: (json['latest_activity'] ?? '').toString(),
    );
  }
}

class TimelineEntryItem {
  final String id;
  final String runId;
  final int round;
  final String kind; // 'llm' | 'operation'
  final String name;
  final String category;
  final String status;
  final String startedAt;
  final String finishedAt;
  final int durationMs;
  final int inputTokens;
  final int outputTokens;
  final int cachedTokens;
  final Map<String, dynamic> llm;
  final Map<String, dynamic> operation;
  final Map<String, dynamic> raw;

  const TimelineEntryItem({
    required this.id,
    this.runId = '',
    this.round = 1,
    this.kind = 'operation',
    this.name = '',
    this.category = '',
    this.status = '',
    this.startedAt = '',
    this.finishedAt = '',
    this.durationMs = 0,
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.cachedTokens = 0,
    this.llm = const {},
    this.operation = const {},
    this.raw = const {},
  });

  factory TimelineEntryItem.fromJson(Map<String, dynamic> json) {
    final tokens = json['tokens'] is Map
        ? Map<String, dynamic>.from(json['tokens'] as Map)
        : const <String, dynamic>{};
    return TimelineEntryItem(
      id: (json['id'] ?? '').toString(),
      runId: (json['runId'] ?? '').toString(),
      round: (json['round'] as num?)?.toInt() ?? 1,
      kind: (json['kind'] ?? 'operation').toString(),
      name: (json['name'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
      startedAt: (json['startedAt'] ?? '').toString(),
      finishedAt: (json['finishedAt'] ?? '').toString(),
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      inputTokens: (tokens['input'] as num?)?.toInt() ?? 0,
      outputTokens: (tokens['output'] as num?)?.toInt() ?? 0,
      cachedTokens: (tokens['cached'] as num?)?.toInt() ?? 0,
      llm: json['llm'] is Map
          ? Map<String, dynamic>.from(json['llm'] as Map)
          : const {},
      operation: json['operation'] is Map
          ? Map<String, dynamic>.from(json['operation'] as Map)
          : const {},
      raw: json['raw'] is Map
          ? Map<String, dynamic>.from(json['raw'] as Map)
          : json,
    );
  }
}

class TimelineRunItem {
  final String id;
  final String status;
  final String mode;
  final int currentRound;
  final int toolCalls;
  final int firstTokenMs;
  final String startedAt;
  final String finishedAt;
  final String errorMessage;

  const TimelineRunItem({
    required this.id,
    this.status = '',
    this.mode = '',
    this.currentRound = 0,
    this.toolCalls = 0,
    this.firstTokenMs = 0,
    this.startedAt = '',
    this.finishedAt = '',
    this.errorMessage = '',
  });

  factory TimelineRunItem.fromJson(Map<String, dynamic> json) {
    return TimelineRunItem(
      id: (json['id'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
      mode: (json['mode'] ?? '').toString(),
      currentRound: (json['current_round'] as num?)?.toInt() ?? 0,
      toolCalls: (json['tool_calls'] as num?)?.toInt() ?? 0,
      firstTokenMs: (json['first_token_ms'] as num?)?.toInt() ?? 0,
      startedAt: (json['started_at'] ?? '').toString(),
      finishedAt: (json['finished_at'] ?? '').toString(),
      errorMessage: (json['error_message'] ?? '').toString(),
    );
  }
}

class SessionTimelineData {
  final String sessionTitle;
  final List<TimelineRunItem> runs;
  final List<TimelineEntryItem> entries;

  const SessionTimelineData({
    this.sessionTitle = '',
    this.runs = const [],
    this.entries = const [],
  });

  factory SessionTimelineData.fromJson(Map<String, dynamic> json) {
    final session = json['session'] is Map ? json['session'] as Map : const {};
    return SessionTimelineData(
      sessionTitle: (session['title'] ?? '').toString(),
      runs: (json['runs'] is List)
          ? (json['runs'] as List)
              .whereType<Map>()
              .map((e) => TimelineRunItem.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
      entries: (json['entries'] is List)
          ? (json['entries'] as List)
              .whereType<Map>()
              .map((e) => TimelineEntryItem.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
    );
  }
}

class SshLogEntry {
  final String id;
  final String command;
  final String cwd;
  final int? exitCode;
  final int durationMs;
  final String stdoutPreview;
  final String stderrPreview;
  final String source;
  final String executedAt;

  const SshLogEntry({
    this.id = '',
    this.command = '',
    this.cwd = '',
    this.exitCode,
    this.durationMs = 0,
    this.stdoutPreview = '',
    this.stderrPreview = '',
    this.source = 'user',
    this.executedAt = '',
  });

  factory SshLogEntry.fromJson(Map<String, dynamic> json) {
    return SshLogEntry(
      id: (json['id'] ?? '').toString(),
      command: (json['command'] ?? '').toString(),
      cwd: (json['cwd'] ?? '').toString(),
      exitCode: (json['exit_code'] as num?)?.toInt(),
      durationMs: (json['duration_ms'] as num?)?.toInt() ?? 0,
      stdoutPreview: (json['stdout_preview'] ?? '').toString(),
      stderrPreview: (json['stderr_preview'] ?? '').toString(),
      source: (json['source'] ?? 'user').toString(),
      executedAt: (json['executed_at'] ?? '').toString(),
    );
  }
}

class SshConnectionItem {
  final String id;
  final String label;
  final String host;
  final int port;
  final String username;
  final String authMethod;
  final String cwd;
  final String status;
  final int commandCount;
  final String lastError;
  final List<SshLogEntry> recentLogs;

  const SshConnectionItem({
    required this.id,
    this.label = '',
    required this.host,
    this.port = 22,
    required this.username,
    this.authMethod = 'password',
    this.cwd = '',
    this.status = 'connected',
    this.commandCount = 0,
    this.lastError = '',
    this.recentLogs = const [],
  });

  String get displayName =>
      label.trim().isNotEmpty ? label.trim() : '$username@$host:$port';

  factory SshConnectionItem.fromJson(Map<String, dynamic> json) {
    return SshConnectionItem(
      id: (json['id'] ?? '').toString(),
      label: (json['label'] ?? '').toString(),
      host: (json['host'] ?? '').toString(),
      port: (json['port'] as num?)?.toInt() ?? 22,
      username: (json['username'] ?? '').toString(),
      authMethod: (json['auth_method'] ?? 'password').toString(),
      cwd: (json['cwd'] ?? '').toString(),
      status: (json['status'] ?? 'connected').toString(),
      commandCount: (json['command_count'] as num?)?.toInt() ?? 0,
      lastError: (json['last_error'] ?? '').toString(),
      recentLogs: (json['recent_logs'] is List)
          ? (json['recent_logs'] as List)
              .whereType<Map>()
              .map((e) => SshLogEntry.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
    );
  }
}

class QuotaChannelBalance {
  final int id;
  final String name;
  final String type;
  final bool enabled;
  final bool supported;
  final bool available;
  final double? balance;
  final double? total;
  final double? used;
  final String currency;
  final String note;
  final String checkedAt;

  const QuotaChannelBalance({
    required this.id,
    required this.name,
    this.type = '',
    this.enabled = true,
    this.supported = false,
    this.available = false,
    this.balance,
    this.total,
    this.used,
    this.currency = 'USD',
    this.note = '',
    this.checkedAt = '',
  });

  factory QuotaChannelBalance.fromJson(Map<String, dynamic> json) {
    return QuotaChannelBalance(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: (json['name'] ?? '').toString(),
      type: (json['type'] ?? '').toString(),
      enabled: json['enabled'] != false,
      supported: json['supported'] == true,
      available: json['available'] == true,
      balance: (json['balance'] as num?)?.toDouble(),
      total: (json['total'] as num?)?.toDouble(),
      used: (json['used'] as num?)?.toDouble(),
      currency: (json['currency'] ?? 'USD').toString(),
      note: (json['note'] ?? '').toString(),
      checkedAt: (json['checkedAt'] ?? json['checked_at'] ?? '').toString(),
    );
  }
}

class QuotaBalancesData {
  final String updatedAt;
  final List<QuotaChannelBalance> channels;

  const QuotaBalancesData({
    this.updatedAt = '',
    this.channels = const [],
  });

  factory QuotaBalancesData.fromJson(Map<String, dynamic> json) {
    return QuotaBalancesData(
      updatedAt: (json['updated_at'] ?? '').toString(),
      channels: (json['channels'] is List)
          ? (json['channels'] as List)
              .whereType<Map>()
              .map((e) =>
                  QuotaChannelBalance.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
    );
  }
}
