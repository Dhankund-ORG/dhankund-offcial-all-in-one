import 'package:web_socket_channel/web_socket_channel.dart';

import 'api_service.dart';
import 'crm_chat_models.dart';

class CrmChatService {
  Future<List<CrmEmployee>> fetchEmployees() async {
    final data = await ApiClient.get('/api/v1/crm-chat/employees');
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => CrmEmployee.fromJson(e.cast<String, dynamic>()))
          .toList();
    }
    return [];
  }

  Future<List<CrmChatRoomSummary>> fetchRooms() async {
    final data = await ApiClient.get('/api/v1/crm-chat/rooms');
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => CrmChatRoomSummary.fromJson(e.cast<String, dynamic>()))
          .toList();
    }
    return [];
  }

  Future<String> createOrOpenDirectRoom(String targetUserId) async {
    final data = await ApiClient.post('/api/v1/crm-chat/rooms/direct', {
      'user_id': targetUserId,
    });
    if (data is Map && data['room'] is Map) {
      return (data['room']['id'] ?? '').toString();
    }
    return '';
  }

  Future<String> createGroupRoom({
    required String name,
    String description = '',
    required List<String> memberIds,
  }) async {
    final data = await ApiClient.post('/api/v1/crm-chat/rooms/group', {
      'name': name,
      'description': description,
      'member_ids': memberIds,
    });
    if (data is Map && data['room'] is Map) {
      return (data['room']['id'] ?? '').toString();
    }
    return '';
  }

  Future<CrmChatRoomDetail> fetchRoomDetail(String roomId) async {
    final data = await ApiClient.get('/api/v1/crm-chat/rooms/$roomId');
    return CrmChatRoomDetail.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<void> updateGroup(String roomId, {String? name, String? description}) async {
    await ApiClient.patch('/api/v1/crm-chat/rooms/$roomId', {
      if (name != null) 'name': name,
      if (description != null) 'description': description,
    });
  }

  Future<void> addGroupMembers(String roomId, List<String> memberIds) async {
    await ApiClient.post('/api/v1/crm-chat/rooms/$roomId/members', {
      'member_ids': memberIds,
    });
  }

  Future<void> removeGroupMember(String roomId, String userId) async {
    await ApiClient.delete('/api/v1/crm-chat/rooms/$roomId/members/$userId');
  }

  Future<CrmChatMessagesBundle> fetchMessages(String roomId, {int limit = 100}) async {
    final data = await ApiClient.get('/api/v1/crm-chat/rooms/$roomId/messages?limit=$limit');
    return CrmChatMessagesBundle.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<CrmChatMessage> sendMessage(
    String roomId, {
    String type = 'text',
    String body = '',
    String? attachmentUrl,
    String? attachmentName,
    String? attachmentMime,
    int? attachmentSize,
    String? replyToId,
  }) async {
    final data = await ApiClient.post('/api/v1/crm-chat/rooms/$roomId/messages', {
      'type': type,
      'body': body,
      if (attachmentUrl != null) 'attachment_url': attachmentUrl,
      if (attachmentName != null) 'attachment_name': attachmentName,
      if (attachmentMime != null) 'attachment_mime': attachmentMime,
      if (attachmentSize != null) 'attachment_size': attachmentSize,
      if (replyToId != null) 'reply_to_id': replyToId,
    });
    final map = (data as Map)['message'] as Map;
    return CrmChatMessage.fromJson(map.cast<String, dynamic>());
  }

  Future<Map<String, List<String>>> toggleReaction(String roomId, String messageId, String emoji) async {
    final data = await ApiClient.post('/api/v1/crm-chat/rooms/$roomId/messages/$messageId/react', {
      'emoji': emoji,
    });
    final raw = (data is Map && data['reactions'] is Map) ? data['reactions'] as Map : const {};
    final out = <String, List<String>>{};
    raw.forEach((k, v) {
      if (v is List) out[k.toString()] = v.map((e) => e.toString()).toList();
    });
    return out;
  }

  Future<void> deleteMessage(String roomId, String messageId) async {
    await ApiClient.delete('/api/v1/crm-chat/rooms/$roomId/messages/$messageId');
  }

  Future<void> markRoomRead(String roomId) async {
    await ApiClient.post('/api/v1/crm-chat/rooms/$roomId/read', const {});
  }

  Future<WebSocketChannel> connectWebSocket() async {
    final ticketRes = await ApiClient.post('/api/v1/crm-chat/ws-ticket', const {});
    final ticket = (ticketRes is Map ? ticketRes['ticket'] : null)?.toString() ?? '';
    if (ticket.isEmpty) {
      throw ApiException('Could not obtain WebSocket ticket');
    }
    final base = ApiClient.baseUrl;
    final wsBase = base.startsWith('https://')
        ? base.replaceFirst('https://', 'wss://')
        : base.replaceFirst('http://', 'ws://');
    final uri = Uri.parse('$wsBase/api/v1/crm-chat/ws?ticket=${Uri.encodeQueryComponent(ticket)}');
    return WebSocketChannel.connect(uri);
  }

  // ==================== ADMIN STAFF MANAGEMENT ====================

  Future<List<CrmEmployee>> fetchStaffAccounts() async {
    final data = await ApiClient.get('/api/v1/crm-staff');
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => CrmEmployee.fromJson(e.cast<String, dynamic>()))
          .toList();
    }
    return [];
  }

  Future<CrmEmployee> createStaffAccount({
    required String name,
    required String email,
    required String password,
    String mobile = '',
    String role = 'staff',
  }) async {
    final data = await ApiClient.post('/api/v1/crm-staff', {
      'name': name,
      'email': email,
      'password': password,
      'mobile': mobile,
      'role': role,
    });
    final map = (data as Map)['employee'] as Map;
    return CrmEmployee.fromJson(map.cast<String, dynamic>());
  }

  Future<CrmEmployee> updateStaffAccount(
    String id, {
    String? name,
    String? mobile,
    String? role,
    bool? isActive,
    String? password,
  }) async {
    final data = await ApiClient.patch('/api/v1/crm-staff/$id', {
      if (name != null) 'name': name,
      if (mobile != null) 'mobile': mobile,
      if (role != null) 'role': role,
      if (isActive != null) 'is_active': isActive,
      if (password != null && password.isNotEmpty) 'password': password,
    });
    final map = (data as Map)['employee'] as Map;
    return CrmEmployee.fromJson(map.cast<String, dynamic>());
  }
}
