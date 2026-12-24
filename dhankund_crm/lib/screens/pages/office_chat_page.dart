import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../api_service.dart';
import '../../cloudflare_r2_service.dart';
import '../../crm_chat_models.dart';
import '../../crm_chat_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/responsive_utils.dart';
import '../../widgets/document_actions.dart';

/// WhatsApp-style internal office messaging app exclusively for CRM staff & admins.
/// All messages and attachments remain inside Dhankund's private Cloudflare D1/R2/DO.
class OfficeChatPage extends StatefulWidget {
  final Map<String, dynamic>? currentUser;

  const OfficeChatPage({super.key, this.currentUser});

  @override
  State<OfficeChatPage> createState() => _OfficeChatPageState();
}

class _OfficeChatPageState extends State<OfficeChatPage> {
  static const Color _waTealDark = Color(0xFF075E54);
  static const Color _waTeal = Color(0xFF128C7E);
  static const Color _waGreen = Color(0xFF25D366);
  static const Color _waOutgoingBubble = Color(0xFFD9FDD3);
  static const Color _waWallpaper = Color(0xFFEFEAE2);
  static const Color _waBlueTick = Color(0xFF53BDEB);
  static const List<String> _quickEmojis = ['👍', '❤️', '😂', '🙏', '✅', '🔥'];

  final CrmChatService _service = CrmChatService();
  final CloudflareR2Service _r2 = CloudflareR2Service();
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _composerCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  late final FocusNode _composerFocusNode;

  List<CrmChatRoomSummary> _rooms = [];
  CrmChatRoomSummary? _selectedRoom;
  CrmChatRoomDetail? _selectedDetail;
  List<CrmChatMessage> _messages = [];
  String? _maxOtherReadAt;
  CrmChatMessage? _replyTarget;

  String _roomFilter = 'All'; // All | Unread | Groups | Direct
  String _searchQuery = '';
  bool _loadingRooms = true;
  bool _loadingMessages = false;
  bool _sending = false;
  bool _wsConnected = false;

  // roomId -> { userId: userName }
  final Map<String, Map<String, String>> _typingByRoom = {};
  Timer? _typingThrottle;
  Timer? _pollTimer;
  Timer? _reconnectTimer;
  WebSocketChannel? _channel;
  StreamSubscription? _wsSub;

  String get _myUserId => (widget.currentUser?['id'] ?? ApiClient.currentUserId ?? '').toString();
  String get _myRole => (widget.currentUser?['role'] ?? ApiClient.currentUserRole ?? '').toString().toLowerCase();
  bool get _isSuperAdmin => _myRole == 'admin';

  @override
  void initState() {
    super.initState();
    _composerFocusNode = FocusNode(
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
          if (HardwareKeyboard.instance.isShiftPressed) {
            return KeyEventResult.ignored;
          }
          _sendText();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
    );
    _loadRooms();
    _connectRealtime();
    _pollTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (!mounted) return;
      _loadRooms(silent: true);
      if (_selectedRoom != null) {
        _loadMessages(_selectedRoom!.id, silent: true);
      }
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _reconnectTimer?.cancel();
    _typingThrottle?.cancel();
    _wsSub?.cancel();
    _channel?.sink.close();
    _searchCtrl.dispose();
    _composerFocusNode.dispose();
    _composerCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _toast(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? AppTheme.rubyRed : _waTeal,
      ),
    );
  }

  Future<void> _connectRealtime() async {
    try {
      await _wsSub?.cancel();
      await _channel?.sink.close();
      final channel = await _service.connectWebSocket();
      if (!mounted) {
        await channel.sink.close();
        return;
      }
      _channel = channel;
      setState(() => _wsConnected = true);
      _wsSub = channel.stream.listen(
        _handleWsEvent,
        onDone: _scheduleReconnect,
        onError: (_) => _scheduleReconnect(),
      );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (!mounted) return;
    setState(() => _wsConnected = false);
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) _connectRealtime();
    });
  }

  void _handleWsEvent(dynamic raw) {
    if (!mounted) return;
    try {
      final decoded = jsonDecode(raw.toString());
      if (decoded is! Map) return;
      final type = (decoded['type'] ?? '').toString();
      final roomId = (decoded['room_id'] ?? '').toString();

      if (type == 'message_created' && decoded['message'] is Map) {
        final msg = CrmChatMessage.fromJson((decoded['message'] as Map).cast<String, dynamic>());
        if (_selectedRoom?.id == roomId) {
          final exists = _messages.any((m) => m.id == msg.id);
          if (!exists) {
            setState(() => _messages = [..._messages, msg]);
            _scrollToBottom();
          }
          if (msg.senderId != _myUserId) {
            _service.markRoomRead(roomId).catchError((_) {});
          }
        }
        _loadRooms(silent: true);
      } else if (type == 'message_reacted' && _selectedRoom?.id == roomId) {
        final msgId = (decoded['message_id'] ?? '').toString();
        final rawReactions = decoded['reactions'] is Map ? decoded['reactions'] as Map : const {};
        final parsed = <String, List<String>>{};
        rawReactions.forEach((k, v) {
          if (v is List) parsed[k.toString()] = v.map((e) => e.toString()).toList();
        });
        setState(() {
          _messages = _messages
              .map((m) => m.id == msgId ? m.copyWith(reactions: parsed) : m)
              .toList();
        });
      } else if (type == 'message_deleted' && _selectedRoom?.id == roomId) {
        final msgId = (decoded['message_id'] ?? '').toString();
        setState(() {
          _messages = _messages
              .map((m) => m.id == msgId ? m.copyWith(deleted: true, body: 'This message was deleted') : m)
              .toList();
        });
        _loadRooms(silent: true);
      } else if (type == 'room_read' && _selectedRoom?.id == roomId) {
        final reader = (decoded['user_id'] ?? '').toString();
        final readAt = (decoded['read_at'] ?? '').toString();
        if (reader != _myUserId && readAt.isNotEmpty) {
          setState(() => _maxOtherReadAt = readAt);
        }
      } else if (type == 'room_created' || type == 'room_updated') {
        _loadRooms(silent: true);
        if (_selectedRoom?.id == roomId) {
          _loadRoomDetail(roomId);
          _loadMessages(roomId, silent: true);
        }
      } else if (type == 'typing') {
        final uid = (decoded['user_id'] ?? '').toString();
        final uname = (decoded['user_name'] ?? 'Staff').toString();
        final isTyping = decoded['is_typing'] == true;
        if (uid.isNotEmpty && uid != _myUserId) {
          setState(() {
            final map = _typingByRoom.putIfAbsent(roomId, () => {});
            if (isTyping) {
              map[uid] = uname;
            } else {
              map.remove(uid);
            }
          });
        }
      }
    } catch (_) {}
  }

  void _sendTypingSignal(bool isTyping) {
    final roomId = _selectedRoom?.id;
    if (roomId == null || !_wsConnected || _channel == null) return;
    try {
      _channel!.sink.add(jsonEncode({
        'type': 'typing',
        'room_id': roomId,
        'is_typing': isTyping,
      }));
    } catch (_) {}
  }

  Future<void> _loadRooms({bool silent = false}) async {
    if (!silent) setState(() => _loadingRooms = true);
    try {
      final rooms = await _service.fetchRooms();
      if (!mounted) return;
      setState(() {
        _rooms = rooms;
        _loadingRooms = false;
        if (_selectedRoom != null) {
          final updated = rooms.where((r) => r.id == _selectedRoom!.id).toList();
          if (updated.isNotEmpty) _selectedRoom = updated.first;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingRooms = false);
      if (!silent) _toast('Could not load chats: $e', error: true);
    }
  }

  Future<void> _openRoom(CrmChatRoomSummary room) async {
    setState(() {
      _selectedRoom = room;
      _selectedDetail = null;
      _replyTarget = null;
      _loadingMessages = true;
    });
    await Future.wait([
      _loadMessages(room.id),
      _loadRoomDetail(room.id),
    ]);
    await _service.markRoomRead(room.id).catchError((_) {});
    await _loadRooms(silent: true);
  }

  Future<void> _openRoomById(String roomId) async {
    await _loadRooms(silent: true);
    final match = _rooms.where((r) => r.id == roomId).toList();
    if (match.isNotEmpty) {
      await _openRoom(match.first);
    }
  }

  Future<void> _loadRoomDetail(String roomId) async {
    try {
      final detail = await _service.fetchRoomDetail(roomId);
      if (!mounted || _selectedRoom?.id != roomId) return;
      setState(() => _selectedDetail = detail);
    } catch (_) {}
  }

  Future<void> _loadMessages(String roomId, {bool silent = false}) async {
    if (!silent) setState(() => _loadingMessages = true);
    try {
      final bundle = await _service.fetchMessages(roomId);
      if (!mounted || _selectedRoom?.id != roomId) return;
      setState(() {
        _messages = bundle.messages;
        _maxOtherReadAt = bundle.maxOtherReadAt;
        _loadingMessages = false;
      });
      if (!silent) _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMessages = false);
      if (!silent) _toast('Could not load messages: $e', error: true);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
      }
    });
  }

  Future<void> _sendText() async {
    final room = _selectedRoom;
    final text = _composerCtrl.text.trim();
    if (room == null || text.isEmpty || _sending) return;
    setState(() => _sending = true);
    _sendTypingSignal(false);
    try {
      final msg = await _service.sendMessage(
        room.id,
        type: 'text',
        body: text,
        replyToId: _replyTarget?.id,
      );
      if (!mounted) return;
      _composerCtrl.clear();
      setState(() {
        _replyTarget = null;
        if (!_messages.any((m) => m.id == msg.id)) {
          _messages = [..._messages, msg];
        }
      });
      _scrollToBottom();
      _loadRooms(silent: true);
    } catch (e) {
      _toast('Send failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _sanitizeFilename(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return cleaned.isEmpty ? 'file' : cleaned;
  }

  Future<void> _attachAndSend(String kind) async {
    final room = _selectedRoom;
    if (room == null || _sending) return;
    final file = await FilePicker.pickFile(
      type: kind == 'image'
          ? FileType.image
          : (kind == 'audio' ? FileType.custom : FileType.any),
      allowedExtensions: kind == 'audio'
          ? const ['mp3', 'wav', 'm4a', 'aac', 'ogg', 'opus', 'amr', 'webm']
          : null,
    );
    if (file == null) return;

    setState(() => _sending = true);
    try {
      final bytes = await file.readAsBytes();
      final ts = DateTime.now().millisecondsSinceEpoch;
      final key = 'crm_chat/${room.id}/${ts}_${_sanitizeFilename(file.name)}';
      final url = await _r2.uploadDocument(key, bytes);
      if (url == null || url.isEmpty) {
        throw Exception('File upload failed (max 25 MB; disallowed types blocked).');
      }
      final lower = file.name.toLowerCase();
      final resolvedType = kind == 'image' ||
              lower.endsWith('.png') ||
              lower.endsWith('.jpg') ||
              lower.endsWith('.jpeg') ||
              lower.endsWith('.webp') ||
              lower.endsWith('.gif')
          ? 'image'
          : (kind == 'audio' ||
                  lower.endsWith('.mp3') ||
                  lower.endsWith('.wav') ||
                  lower.endsWith('.m4a') ||
                  lower.endsWith('.aac') ||
                  lower.endsWith('.ogg') ||
                  lower.endsWith('.amr')
              ? 'audio'
              : 'document');

      final msg = await _service.sendMessage(
        room.id,
        type: resolvedType,
        body: _composerCtrl.text.trim(),
        attachmentUrl: url,
        attachmentName: file.name,
        attachmentSize: bytes.length,
        replyToId: _replyTarget?.id,
      );
      if (!mounted) return;
      _composerCtrl.clear();
      setState(() {
        _replyTarget = null;
        if (!_messages.any((m) => m.id == msg.id)) {
          _messages = [..._messages, msg];
        }
      });
      _scrollToBottom();
      _loadRooms(silent: true);
    } catch (e) {
      _toast('Could not send file: $e', error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _openChatAttachment(String rawUrl) async {
    try {
      final signed = await _r2.getBankerDocumentUrl(rawUrl);
      if (!mounted) return;
      if (signed == null || signed.isEmpty) {
        _toast('Could not open confidential attachment.', error: true);
        return;
      }
      await openDocumentLink(context, signed);
    } catch (e) {
      _toast('Could not open file: $e', error: true);
    }
  }

  Future<void> _reactToMessage(CrmChatMessage msg, String emoji) async {
    final room = _selectedRoom;
    if (room == null) return;
    try {
      final updated = await _service.toggleReaction(room.id, msg.id, emoji);
      if (!mounted) return;
      setState(() {
        _messages = _messages.map((m) => m.id == msg.id ? m.copyWith(reactions: updated) : m).toList();
      });
    } catch (e) {
      _toast('Reaction failed: $e', error: true);
    }
  }

  Future<void> _deleteMessage(CrmChatMessage msg) async {
    final room = _selectedRoom;
    if (room == null) return;
    try {
      await _service.deleteMessage(room.id, msg.id);
      if (!mounted) return;
      setState(() {
        _messages = _messages
            .map((m) => m.id == msg.id ? m.copyWith(deleted: true, body: 'This message was deleted') : m)
            .toList();
      });
      _loadRooms(silent: true);
    } catch (e) {
      _toast('Could not delete message: $e', error: true);
    }
  }

  // ==================== DIALOGS: NEW CHAT, NEW GROUP, GROUP INFO, STAFF MANAGER ====================

  Future<void> _showNewDirectChatDialog() async {
    List<CrmEmployee> employees = [];
    try {
      employees = (await _service.fetchEmployees()).where((e) => e.id != _myUserId).toList();
    } catch (e) {
      _toast('Could not load employees: $e', error: true);
      return;
    }
    if (!mounted) return;
    String search = '';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final filtered = employees
              .where((e) =>
                  e.name.toLowerCase().contains(search.toLowerCase()) ||
                  e.email.toLowerCase().contains(search.toLowerCase()))
              .toList();
          return AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.person_search, color: _waTeal),
                SizedBox(width: 8),
                Text('Start New Office Chat'),
              ],
            ),
            content: SizedBox(
              width: ResponsiveUtils.dialogWidth(ctx, 420),
              height: 380,
              child: Column(
                children: [
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search colleague by name or email...',
                      prefixIcon: Icon(Icons.search, size: 18),
                      isDense: true,
                    ),
                    onChanged: (v) => setDialogState(() => search = v),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(
                            child: Text(
                              employees.isEmpty
                                  ? 'No other CRM employees found yet.\nAdmins can add office staff via the Staff Manager button.'
                                  : 'No matching colleague.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                            ),
                          )
                        : ListView.separated(
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) => const Divider(height: 1),
                            itemBuilder: (_, i) {
                              final emp = filtered[i];
                              return ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: _waTeal.withOpacity(0.15),
                                  child: Text(
                                    emp.name.isNotEmpty ? emp.name[0].toUpperCase() : 'S',
                                    style: const TextStyle(color: _waTealDark, fontWeight: FontWeight.bold),
                                  ),
                                ),
                                title: Text(emp.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                subtitle: Text('${emp.email} • ${emp.role.toUpperCase()}', style: const TextStyle(fontSize: 12)),
                                onTap: () async {
                                  Navigator.pop(ctx);
                                  try {
                                    final roomId = await _service.createOrOpenDirectRoom(emp.id);
                                    if (roomId.isNotEmpty) await _openRoomById(roomId);
                                  } catch (e) {
                                    _toast('Could not start chat: $e', error: true);
                                  }
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showCreateGroupDialog() async {
    List<CrmEmployee> employees = [];
    try {
      employees = (await _service.fetchEmployees()).where((e) => e.id != _myUserId).toList();
    } catch (e) {
      _toast('Could not load employees: $e', error: true);
      return;
    }
    if (!mounted) return;
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final selectedIds = <String>{};
    bool creating = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.group_add, color: _waTeal),
              SizedBox(width: 8),
              Text('Create New Office Group'),
            ],
          ),
          content: SizedBox(
            width: ResponsiveUtils.dialogWidth(ctx, 460),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Group Name *',
                    hintText: 'e.g., Sales Team, Loan Operations, Indore Branch',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Group Description (Optional)',
                    hintText: 'Confidential internal office updates only',
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Select Office Members (${selectedIds.length} selected)',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 220,
                  child: employees.isEmpty
                      ? const Center(
                          child: Text(
                            'You can create the group now and add staff members later.',
                            style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                          ),
                        )
                      : ListView.builder(
                          itemCount: employees.length,
                          itemBuilder: (_, i) {
                            final emp = employees[i];
                            final checked = selectedIds.contains(emp.id);
                            return CheckboxListTile(
                              dense: true,
                              value: checked,
                              activeColor: _waTeal,
                              title: Text(emp.name),
                              subtitle: Text('${emp.email} (${emp.role})', style: const TextStyle(fontSize: 11)),
                              onChanged: (v) {
                                setDialogState(() {
                                  if (v == true) {
                                    selectedIds.add(emp.id);
                                  } else {
                                    selectedIds.remove(emp.id);
                                  }
                                });
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: creating ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: _waTeal),
              onPressed: creating
                  ? null
                  : () async {
                      if (nameCtrl.text.trim().isEmpty) {
                        _toast('Group name is required', error: true);
                        return;
                      }
                      setDialogState(() => creating = true);
                      try {
                        final roomId = await _service.createGroupRoom(
                          name: nameCtrl.text.trim(),
                          description: descCtrl.text.trim(),
                          memberIds: selectedIds.toList(),
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (roomId.isNotEmpty) await _openRoomById(roomId);
                        _toast('Office group created!');
                      } catch (e) {
                        _toast('Could not create group: $e', error: true);
                        if (ctx.mounted) setDialogState(() => creating = false);
                      }
                    },
              icon: const Icon(Icons.check, size: 16),
              label: const Text('Create Group'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    descCtrl.dispose();
  }

  Future<void> _showGroupInfoDialog() async {
    final detail = _selectedDetail;
    if (detail == null || detail.type != 'group') return;
    final canManage = detail.myRole == 'admin' || _isSuperAdmin;
    final nameCtrl = TextEditingController(text: detail.name);
    final descCtrl = TextEditingController(text: detail.description);
    List<CrmEmployee> allEmployees = [];
    try {
      allEmployees = await _service.fetchEmployees();
    } catch (_) {}
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final currentMemberIds = detail.members.map((m) => m.userId).toSet();
          final addable = allEmployees.where((e) => !currentMemberIds.contains(e.id)).toList();

          return AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.groups, color: _waTeal),
                const SizedBox(width: 8),
                Expanded(child: Text(detail.name, overflow: TextOverflow.ellipsis)),
              ],
            ),
            content: SizedBox(
              width: ResponsiveUtils.dialogWidth(ctx, 480),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (canManage) ...[
                      TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Group Name')),
                      const SizedBox(height: 8),
                      TextField(controller: descCtrl, decoration: const InputDecoration(labelText: 'Description')),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton(
                          onPressed: () async {
                            try {
                              await _service.updateGroup(detail.id, name: nameCtrl.text.trim(), description: descCtrl.text.trim());
                              if (ctx.mounted) Navigator.pop(ctx);
                              await _loadRoomDetail(detail.id);
                              await _loadRooms(silent: true);
                              _toast('Group updated');
                            } catch (e) {
                              _toast('Update failed: $e', error: true);
                            }
                          },
                          child: const Text('Save Group Info'),
                        ),
                      ),
                      const Divider(height: 20),
                    ] else if (detail.description.isNotEmpty) ...[
                      Text(detail.description, style: const TextStyle(color: AppTheme.textSecondary)),
                      const Divider(height: 20),
                    ],
                    Text('Members (${detail.members.length})', style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    ...detail.members.map((m) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            radius: 16,
                            backgroundColor: _waTeal.withOpacity(0.15),
                            child: Text(m.name.isNotEmpty ? m.name[0].toUpperCase() : 'M',
                                style: const TextStyle(fontSize: 12, color: _waTealDark, fontWeight: FontWeight.bold)),
                          ),
                          title: Text('${m.name}${m.userId == _myUserId ? " (You)" : ""}'),
                          subtitle: Text('${m.email} • ${m.groupRole.toUpperCase()}', style: const TextStyle(fontSize: 11)),
                          trailing: (canManage && m.userId != _myUserId)
                              ? IconButton(
                                  tooltip: 'Remove from group',
                                  icon: const Icon(Icons.person_remove_outlined, size: 18, color: AppTheme.rubyRed),
                                  onPressed: () async {
                                    try {
                                      await _service.removeGroupMember(detail.id, m.userId);
                                      if (ctx.mounted) Navigator.pop(ctx);
                                      await _loadRoomDetail(detail.id);
                                      await _loadMessages(detail.id, silent: true);
                                      await _loadRooms(silent: true);
                                    } catch (e) {
                                      _toast('Could not remove member: $e', error: true);
                                    }
                                  },
                                )
                              : null,
                        )),
                    if (canManage && addable.isNotEmpty) ...[
                      const Divider(height: 20),
                      const Text('Add Office Colleague', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: addable.map((emp) => ActionChip(
                              avatar: const Icon(Icons.add, size: 15),
                              label: Text(emp.name, style: const TextStyle(fontSize: 12)),
                              onPressed: () async {
                                try {
                                  await _service.addGroupMembers(detail.id, [emp.id]);
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  await _loadRoomDetail(detail.id);
                                  await _loadMessages(detail.id, silent: true);
                                  await _loadRooms(silent: true);
                                  _toast('${emp.name} added to group');
                                } catch (e) {
                                  _toast('Could not add member: $e', error: true);
                                }
                              },
                            )).toList(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton.icon(
                onPressed: () async {
                  try {
                    await _service.removeGroupMember(detail.id, _myUserId);
                    if (ctx.mounted) Navigator.pop(ctx);
                    setState(() {
                      _selectedRoom = null;
                      _selectedDetail = null;
                      _messages = [];
                    });
                    await _loadRooms(silent: true);
                    _toast('You left the group');
                  } catch (e) {
                    _toast('Could not leave group: $e', error: true);
                  }
                },
                icon: const Icon(Icons.exit_to_app, color: AppTheme.rubyRed, size: 16),
                label: const Text('Leave Group', style: TextStyle(color: AppTheme.rubyRed)),
              ),
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            ],
          );
        },
      ),
    );
    nameCtrl.dispose();
    descCtrl.dispose();
  }

  Future<void> _showStaffManagerDialog() async {
    if (!_isSuperAdmin) return;
    List<CrmEmployee> staffList = [];
    try {
      staffList = await _service.fetchStaffAccounts();
    } catch (e) {
      _toast('Could not load CRM staff: $e', error: true);
      return;
    }
    if (!mounted) return;

    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final mobileCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    String role = 'staff';
    bool busy = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> reloadStaff() async {
            final fresh = await _service.fetchStaffAccounts();
            if (ctx.mounted) setDialogState(() => staffList = fresh);
          }

          return AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.manage_accounts, color: _waTeal),
                SizedBox(width: 8),
                Text('CRM Office Staff Management (Admin Only)'),
              ],
            ),
            content: SizedBox(
              width: ResponsiveUtils.dialogWidth(ctx, 600),
              height: 520,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.obsidianLight,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Add New Office Employee', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: nameCtrl,
                                decoration: const InputDecoration(labelText: 'Full Name *', isDense: true),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: emailCtrl,
                                decoration: const InputDecoration(labelText: 'Office Email *', isDense: true),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: mobileCtrl,
                                decoration: const InputDecoration(labelText: 'Mobile No.', isDense: true),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: passCtrl,
                                obscureText: true,
                                decoration: const InputDecoration(labelText: 'Password (min 6) *', isDense: true),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 115,
                              child: DropdownButtonFormField<String>(
                                value: role,
                                isExpanded: true,
                                decoration: const InputDecoration(labelText: 'Role', isDense: true),
                                items: const [
                                  DropdownMenuItem(value: 'staff', child: Text('Staff')),
                                  DropdownMenuItem(value: 'admin', child: Text('Admin')),
                                ],
                                onChanged: (v) => setDialogState(() => role = v ?? 'staff'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerRight,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(backgroundColor: _waTeal),
                            onPressed: busy
                                ? null
                                : () async {
                                    if (nameCtrl.text.trim().isEmpty ||
                                        emailCtrl.text.trim().isEmpty ||
                                        passCtrl.text.length < 6) {
                                      _toast('Enter name, valid email, and password (min 6 chars).', error: true);
                                      return;
                                    }
                                    setDialogState(() => busy = true);
                                    try {
                                      await _service.createStaffAccount(
                                        name: nameCtrl.text.trim(),
                                        email: emailCtrl.text.trim(),
                                        mobile: mobileCtrl.text.trim(),
                                        password: passCtrl.text,
                                        role: role,
                                      );
                                      nameCtrl.clear();
                                      emailCtrl.clear();
                                      mobileCtrl.clear();
                                      passCtrl.clear();
                                      await reloadStaff();
                                      _toast('Office staff account created!');
                                    } catch (e) {
                                      _toast('Failed: $e', error: true);
                                    } finally {
                                      if (ctx.mounted) setDialogState(() => busy = false);
                                    }
                                  },
                            icon: const Icon(Icons.person_add, size: 16),
                            label: const Text('Create Employee Login'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text('CRM Employees (${staffList.length})', style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Expanded(
                    child: ListView.separated(
                      itemCount: staffList.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final emp = staffList[i];
                        final isMe = emp.id == _myUserId;
                        return ListTile(
                          dense: true,
                          leading: CircleAvatar(
                            backgroundColor: (emp.isActive ? _waTeal : Colors.grey).withOpacity(0.15),
                            child: Text(
                              emp.name.isNotEmpty ? emp.name[0].toUpperCase() : 'E',
                              style: TextStyle(color: emp.isActive ? _waTealDark : Colors.grey, fontWeight: FontWeight.bold),
                            ),
                          ),
                          title: Row(
                            children: [
                              Expanded(child: Text('${emp.name}${isMe ? " (You)" : ""}', overflow: TextOverflow.ellipsis)),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: (emp.isActive ? AppTheme.emeraldGreen : AppTheme.rubyRed).withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  emp.isActive ? 'ACTIVE' : 'DEACTIVATED',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: emp.isActive ? AppTheme.emeraldGreen : AppTheme.rubyRed,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          subtitle: Text('${emp.email} • ${emp.role.toUpperCase()}', style: const TextStyle(fontSize: 11)),
                          trailing: isMe
                              ? null
                              : Switch(
                                  value: emp.isActive,
                                  activeColor: AppTheme.emeraldGreen,
                                  onChanged: (val) async {
                                    try {
                                      await _service.updateStaffAccount(emp.id, isActive: val);
                                      await reloadStaff();
                                      _toast(val ? '${emp.name} reactivated' : '${emp.name} deactivated immediately');
                                    } catch (e) {
                                      _toast('Update failed: $e', error: true);
                                    }
                                  },
                                ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            ],
          );
        },
      ),
    );
    nameCtrl.dispose();
    emailCtrl.dispose();
    mobileCtrl.dispose();
    passCtrl.dispose();
  }

  // ==================== BUILD UI ====================

  List<CrmChatRoomSummary> get _filteredRooms {
    final q = _searchQuery.trim().toLowerCase();
    return _rooms.where((r) {
      if (_roomFilter == 'Unread' && r.unreadCount <= 0) return false;
      if (_roomFilter == 'Groups' && !r.isGroup) return false;
      if (_roomFilter == 'Direct' && r.isGroup) return false;
      if (q.isNotEmpty) {
        final hay = '${r.name} ${r.lastMessageText} ${r.peer?.email ?? ''}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  String _formatClock(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final ap = dt.hour >= 12 ? 'PM' : 'AM';
    return '$h:$m $ap';
  }

  String _formatDayDivider(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final msgDay = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(msgDay).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  Color _senderColor(String senderId) {
    const palette = [
      Color(0xFF075E54),
      Color(0xFF1E40AF),
      Color(0xFF9333EA),
      Color(0xFFB45309),
      Color(0xFFBE123C),
      Color(0xFF0F766E),
    ];
    return palette[senderId.hashCode.abs() % palette.length];
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width > 920;
    if (!wide) {
      return _selectedRoom != null
          ? _buildChatPane(standalone: true)
          : _buildRoomsPane();
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 360,
          child: _buildRoomsPane(),
        ),
        Expanded(
          child: _selectedRoom == null ? _buildWelcomePane() : _buildChatPane(standalone: false),
        ),
      ],
    );
  }

  Widget _buildRoomsPane() {
    final rooms = _filteredRooms;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(right: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Column(
        children: [
          // WhatsApp-style dark teal header
          Container(
            color: _waTealDark,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                const Icon(Icons.lock_outline, color: _waGreen, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Office Chat', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                      Text('Confidential • CRM Staff Only', style: TextStyle(color: Colors.white70, fontSize: 11)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'New 1-to-1 Chat',
                  icon: const Icon(Icons.chat, color: Colors.white, size: 20),
                  onPressed: _showNewDirectChatDialog,
                ),
                IconButton(
                  tooltip: 'New Group',
                  icon: const Icon(Icons.group_add, color: Colors.white, size: 22),
                  onPressed: _showCreateGroupDialog,
                ),
                if (_isSuperAdmin)
                  IconButton(
                    tooltip: 'Manage Office Staff',
                    icon: const Icon(Icons.manage_accounts, color: Colors.white, size: 21),
                    onPressed: _showStaffManagerDialog,
                  ),
              ],
            ),
          ),
          // Search & Filter chips
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Search office chats or groups...',
                prefixIcon: const Icon(Icons.search, size: 18),
                isDense: true,
                filled: true,
                fillColor: const Color(0xFFF0F2F5),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (v) => setState(() => _searchQuery = v),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: ['All', 'Unread', 'Groups', 'Direct'].map((f) {
                  final sel = _roomFilter == f;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(f, style: TextStyle(fontSize: 11, color: sel ? _waTealDark : AppTheme.textSecondary)),
                      selected: sel,
                      selectedColor: _waGreen.withOpacity(0.2),
                      onSelected: (_) => setState(() => _roomFilter = f),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _loadingRooms
                ? const Center(child: CircularProgressIndicator())
                : rooms.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.forum_outlined, size: 48, color: _waTeal.withOpacity(0.4)),
                              const SizedBox(height: 12),
                              const Text(
                                'No office chats yet',
                                style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Start a 1-to-1 chat with a colleague or create an office group.',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                              ),
                              const SizedBox(height: 14),
                              Wrap(
                                spacing: 8,
                                children: [
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(backgroundColor: _waTeal),
                                    onPressed: _showNewDirectChatDialog,
                                    icon: const Icon(Icons.chat, size: 15),
                                    label: const Text('New Chat', style: TextStyle(fontSize: 12)),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _showCreateGroupDialog,
                                    icon: const Icon(Icons.group_add, size: 15),
                                    label: const Text('New Group', style: TextStyle(fontSize: 12)),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        itemCount: rooms.length,
                        separatorBuilder: (_, __) => const Divider(height: 1, indent: 70),
                        itemBuilder: (_, i) {
                          final room = rooms[i];
                          final selected = _selectedRoom?.id == room.id;
                          return ListTile(
                            selected: selected,
                            selectedTileColor: const Color(0xFFF0F2F5),
                            leading: CircleAvatar(
                              backgroundColor: room.isGroup ? _waTealDark : _waTeal,
                              child: room.isGroup
                                  ? const Icon(Icons.groups, color: Colors.white, size: 20)
                                  : Text(
                                      room.name.isNotEmpty ? room.name[0].toUpperCase() : 'C',
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                    ),
                            ),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    room.name,
                                    style: TextStyle(
                                      fontWeight: room.unreadCount > 0 ? FontWeight.bold : FontWeight.w600,
                                      fontSize: 14,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  _formatClock(room.lastMessageAt),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: room.unreadCount > 0 ? _waTeal : AppTheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                            subtitle: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    room.lastMessageText.isEmpty ? 'Tap to start messaging' : room.lastMessageText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                                  ),
                                ),
                                if (room.unreadCount > 0)
                                  Container(
                                    margin: const EdgeInsets.only(left: 6),
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: _waGreen,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      '${room.unreadCount}',
                                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                              ],
                            ),
                            onTap: () => _openRoom(room),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildWelcomePane() {
    return Container(
      color: _waWallpaper,
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 440),
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.92),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircleAvatar(
                radius: 34,
                backgroundColor: _waTealDark,
                child: Icon(Icons.verified_user, color: _waGreen, size: 34),
              ),
              const SizedBox(height: 16),
              const Text(
                'Dhankund Internal Office Chat',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
              ),
              const SizedBox(height: 8),
              const Text(
                'Keep all internal office discussions, client files, and team groups strictly inside the Dhankund CRM. Only authorized active employees can access this channel.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AppTheme.textSecondary, height: 1.5),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: _waTeal),
                    onPressed: _showNewDirectChatDialog,
                    icon: const Icon(Icons.chat, size: 16),
                    label: const Text('Start 1-to-1 Chat'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _showCreateGroupDialog,
                    icon: const Icon(Icons.group_add, size: 16),
                    label: const Text('Create Office Group'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChatPane({required bool standalone}) {
    final room = _selectedRoom!;
    final typingUsers = (_typingByRoom[room.id] ?? const {}).values.toList();
    String subtitle;
    if (typingUsers.isNotEmpty) {
      subtitle = '${typingUsers.join(", ")} typing...';
    } else if (room.isGroup) {
      subtitle = '${_selectedDetail?.members.length ?? room.memberCount} members • Confidential Group';
    } else {
      subtitle = '${room.peer?.email ?? ''} • ${_wsConnected ? "Live" : "Syncing"}';
    }

    return Container(
      color: _waWallpaper,
      child: Column(
        children: [
          // Top Chat Header
          Container(
            color: _waTealDark,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                if (standalone)
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: () => setState(() => _selectedRoom = null),
                  ),
                CircleAvatar(
                  backgroundColor: _waTeal,
                  child: room.isGroup
                      ? const Icon(Icons.groups, color: Colors.white, size: 20)
                      : Text(
                          room.name.isNotEmpty ? room.name[0].toUpperCase() : 'C',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: InkWell(
                    onTap: room.isGroup ? _showGroupInfoDialog : null,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(room.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                        Text(
                          subtitle,
                          style: TextStyle(
                            color: typingUsers.isNotEmpty ? _waGreen : Colors.white70,
                            fontSize: 11,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.shield_outlined, size: 13, color: _wsConnected ? _waGreen : Colors.amber),
                      const SizedBox(width: 4),
                      const Text('CRM PRIVATE', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
                if (room.isGroup)
                  IconButton(
                    tooltip: 'Group Info & Members',
                    icon: const Icon(Icons.info_outline, color: Colors.white),
                    onPressed: _showGroupInfoDialog,
                  ),
                IconButton(
                  tooltip: 'Refresh Messages',
                  icon: const Icon(Icons.refresh, color: Colors.white, size: 20),
                  onPressed: () => _loadMessages(room.id),
                ),
              ],
            ),
          ),

          // Confidentiality Banner
          Container(
            width: double.infinity,
            color: const Color(0xFFFFF8DC),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.lock, size: 13, color: Color(0xFF92400E)),
                SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'Office Internal Channel — Confidential company messages & files stay strictly within Dhankund CRM.',
                    style: TextStyle(fontSize: 11, color: Color(0xFF92400E)),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),

          // Messages List
          Expanded(
            child: _loadingMessages
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                    ? const Center(
                        child: Text(
                          'Say hello! Messages here are visible only to members of this office chat.',
                          style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                        itemCount: _messages.length,
                        itemBuilder: (_, index) {
                          final msg = _messages[index];
                          final prevDay = index > 0 ? _formatDayDivider(_messages[index - 1].createdAt) : '';
                          final curDay = _formatDayDivider(msg.createdAt);
                          final showDivider = curDay.isNotEmpty && curDay != prevDay;

                          return Column(
                            children: [
                              if (showDivider)
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.9),
                                      borderRadius: BorderRadius.circular(10),
                                      boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4)],
                                    ),
                                    child: Text(curDay, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.textSecondary)),
                                  ),
                                ),
                              _buildMessageBubble(msg, isGroup: room.isGroup),
                            ],
                          );
                        },
                      ),
          ),

          // Reply Banner
          if (_replyTarget != null)
            Container(
              color: const Color(0xFFF0F2F5),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Container(width: 4, height: 34, color: _waTeal),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_replyTarget!.senderName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: _waTealDark)),
                        Text(
                          _replyTarget!.body.isNotEmpty ? _replyTarget!.body : (_replyTarget!.attachmentName ?? _replyTarget!.type),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() => _replyTarget = null),
                  ),
                ],
              ),
            ),

          // Composer Bar
          Container(
            color: const Color(0xFFF0F2F5),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                PopupMenuButton<String>(
                  tooltip: 'Attach confidential file',
                  icon: const Icon(Icons.attach_file, color: _waTealDark),
                  onSelected: _attachAndSend,
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'image',
                      child: Row(children: [Icon(Icons.image, size: 18, color: _waTeal), SizedBox(width: 8), Text('Image / Photo')]),
                    ),
                    PopupMenuItem(
                      value: 'document',
                      child: Row(children: [Icon(Icons.description, size: 18, color: AppTheme.royalGold), SizedBox(width: 8), Text('Document (PDF / Office)')]),
                    ),
                    PopupMenuItem(
                      value: 'audio',
                      child: Row(children: [Icon(Icons.mic, size: 18, color: AppTheme.emeraldGreen), SizedBox(width: 8), Text('Audio / Call Recording')]),
                    ),
                  ],
                ),
                Expanded(
                  child: TextField(
                    controller: _composerCtrl,
                    focusNode: _composerFocusNode,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    decoration: InputDecoration(
                      hintText: 'Type a confidential office message...',
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (v) {
                      _sendTypingSignal(v.trim().isNotEmpty);
                      _typingThrottle?.cancel();
                      _typingThrottle = Timer(const Duration(seconds: 3), () => _sendTypingSignal(false));
                    },
                    onSubmitted: (_) => _sendText(),
                  ),
                ),
                const SizedBox(width: 10),
                CircleAvatar(
                  backgroundColor: _waTeal,
                  radius: 22,
                  child: _sending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : IconButton(
                          icon: const Icon(Icons.send, color: Colors.white, size: 20),
                          onPressed: _sendText,
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(CrmChatMessage msg, {required bool isGroup}) {
    if (msg.type == 'system') {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFFE1F5FE),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(msg.body, style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary)),
          ),
        ),
      );
    }

    final isMine = msg.senderId == _myUserId;
    final isReadByOther = isMine &&
        _maxOtherReadAt != null &&
        msg.createdAt != null &&
        _maxOtherReadAt!.compareTo(msg.createdAt!) >= 0;

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          crossAxisAlignment: isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
              decoration: BoxDecoration(
                color: isMine ? _waOutgoingBubble : Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(12),
                  topRight: const Radius.circular(12),
                  bottomLeft: Radius.circular(isMine ? 12 : 2),
                  bottomRight: Radius.circular(isMine ? 2 : 12),
                ),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 3, offset: const Offset(0, 1))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!isMine && isGroup)
                        Flexible(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 3, right: 8),
                            child: Text(
                              msg.senderName,
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: _senderColor(msg.senderId)),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      if (!msg.deleted)
                        PopupMenuButton<String>(
                          padding: EdgeInsets.zero,
                          iconSize: 16,
                          icon: const Icon(Icons.keyboard_arrow_down, size: 16, color: AppTheme.textSecondary),
                          onSelected: (action) {
                            if (action == 'reply') {
                              setState(() => _replyTarget = msg);
                            } else if (action == 'delete') {
                              _deleteMessage(msg);
                            } else if (action.startsWith('react:')) {
                              _reactToMessage(msg, action.substring(6));
                            }
                          },
                          itemBuilder: (_) => [
                            const PopupMenuItem(value: 'reply', child: Text('Reply')),
                            ..._quickEmojis.map((e) => PopupMenuItem(value: 'react:$e', child: Text('React $e'))),
                            if (isMine || _isSuperAdmin)
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text('Delete message', style: TextStyle(color: AppTheme.rubyRed)),
                              ),
                          ],
                        ),
                    ],
                  ),
                  if (msg.replyTo != null && !msg.deleted)
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(8),
                        border: const Border(left: BorderSide(color: _waTeal, width: 3)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(msg.replyTo!.senderName, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _waTealDark)),
                          Text(msg.replyTo!.preview, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary)),
                        ],
                      ),
                    ),
                  if (!msg.deleted && msg.attachmentUrl != null && msg.attachmentUrl!.isNotEmpty)
                    InkWell(
                      onTap: () => _openChatAttachment(msg.attachmentUrl!),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.04),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.black.withOpacity(0.08)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              msg.type == 'image'
                                  ? Icons.image_outlined
                                  : (msg.type == 'audio' ? Icons.graphic_eq : Icons.description_outlined),
                              color: _waTealDark,
                              size: 22,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                msg.attachmentName ?? 'Open Attachment',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _waTealDark),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            const Icon(Icons.open_in_new, size: 15, color: _waTeal),
                          ],
                        ),
                      ),
                    ),
                  if (msg.body.isNotEmpty)
                    Text(
                      msg.body,
                      style: TextStyle(
                        fontSize: 14,
                        fontStyle: msg.deleted ? FontStyle.italic : FontStyle.normal,
                        color: msg.deleted ? AppTheme.textSecondary : AppTheme.textPrimary,
                      ),
                    ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        _formatClock(msg.createdAt),
                        style: const TextStyle(fontSize: 10, color: AppTheme.textSecondary),
                      ),
                      if (isMine && !msg.deleted) ...[
                        const SizedBox(width: 4),
                        Icon(
                          Icons.done_all,
                          size: 14,
                          color: isReadByOther ? _waBlueTick : AppTheme.textSecondary,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            if (msg.reactions.isNotEmpty && !msg.deleted)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Wrap(
                  spacing: 4,
                  children: msg.reactions.entries.map((entry) {
                    final mine = entry.value.contains(_myUserId);
                    return InkWell(
                      onTap: () => _reactToMessage(msg, entry.key),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: mine ? _waGreen.withOpacity(0.2) : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: mine ? _waTeal : const Color(0xFFE2E8F0)),
                        ),
                        child: Text('${entry.key} ${entry.value.length}', style: const TextStyle(fontSize: 11)),
                      ),
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
