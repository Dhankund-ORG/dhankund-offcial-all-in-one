class CrmEmployee {
  final String id;
  final String name;
  final String email;
  final String mobile;
  final String role;
  final bool isActive;
  final String? profilePictureUrl;

  const CrmEmployee({
    required this.id,
    required this.name,
    required this.email,
    required this.mobile,
    required this.role,
    required this.isActive,
    this.profilePictureUrl,
  });

  factory CrmEmployee.fromJson(Map<String, dynamic> j) {
    return CrmEmployee(
      id: (j['id'] ?? '').toString(),
      name: (j['name'] ?? j['email'] ?? 'Office Staff').toString(),
      email: (j['email'] ?? '').toString(),
      mobile: (j['mobile'] ?? '').toString(),
      role: (j['role'] ?? 'staff').toString().toLowerCase(),
      isActive: j['is_active'] != false && j['is_active'] != 0,
      profilePictureUrl: j['profile_picture_url']?.toString(),
    );
  }
}

class CrmChatRoomSummary {
  final String id;
  final String type; // 'direct' | 'group'
  final String name;
  final String description;
  final String myRole;
  final int memberCount;
  final int unreadCount;
  final String lastMessageText;
  final String? lastMessageAt;
  final String? lastMessageBy;
  final CrmEmployee? peer;

  const CrmChatRoomSummary({
    required this.id,
    required this.type,
    required this.name,
    required this.description,
    required this.myRole,
    required this.memberCount,
    required this.unreadCount,
    required this.lastMessageText,
    this.lastMessageAt,
    this.lastMessageBy,
    this.peer,
  });

  bool get isGroup => type == 'group';

  factory CrmChatRoomSummary.fromJson(Map<String, dynamic> j) {
    return CrmChatRoomSummary(
      id: (j['id'] ?? '').toString(),
      type: (j['type'] ?? 'direct').toString(),
      name: (j['name'] ?? 'Office Chat').toString(),
      description: (j['description'] ?? '').toString(),
      myRole: (j['my_role'] ?? 'member').toString(),
      memberCount: (j['member_count'] as num?)?.toInt() ?? 0,
      unreadCount: (j['unread_count'] as num?)?.toInt() ?? 0,
      lastMessageText: (j['last_message_text'] ?? '').toString(),
      lastMessageAt: j['last_message_at']?.toString(),
      lastMessageBy: j['last_message_by']?.toString(),
      peer: j['peer'] is Map ? CrmEmployee.fromJson((j['peer'] as Map).cast<String, dynamic>()) : null,
    );
  }
}

class CrmChatMember {
  final String userId;
  final String name;
  final String email;
  final String staffRole;
  final String groupRole;
  final bool isActive;
  final String? lastReadAt;

  const CrmChatMember({
    required this.userId,
    required this.name,
    required this.email,
    required this.staffRole,
    required this.groupRole,
    required this.isActive,
    this.lastReadAt,
  });

  factory CrmChatMember.fromJson(Map<String, dynamic> j) {
    return CrmChatMember(
      userId: (j['user_id'] ?? '').toString(),
      name: (j['name'] ?? j['email'] ?? 'Office Staff').toString(),
      email: (j['email'] ?? '').toString(),
      staffRole: (j['staff_role'] ?? 'staff').toString(),
      groupRole: (j['group_role'] ?? 'member').toString(),
      isActive: j['is_active'] != false && j['is_active'] != 0,
      lastReadAt: j['last_read_at']?.toString(),
    );
  }
}

class CrmChatRoomDetail {
  final String id;
  final String type;
  final String name;
  final String description;
  final String myRole;
  final List<CrmChatMember> members;

  const CrmChatRoomDetail({
    required this.id,
    required this.type,
    required this.name,
    required this.description,
    required this.myRole,
    required this.members,
  });

  factory CrmChatRoomDetail.fromJson(Map<String, dynamic> j) {
    final rawMembers = j['members'] is List ? j['members'] as List : const [];
    return CrmChatRoomDetail(
      id: (j['id'] ?? '').toString(),
      type: (j['type'] ?? 'direct').toString(),
      name: (j['name'] ?? '').toString(),
      description: (j['description'] ?? '').toString(),
      myRole: (j['my_role'] ?? 'member').toString(),
      members: rawMembers
          .whereType<Map>()
          .map((m) => CrmChatMember.fromJson(m.cast<String, dynamic>()))
          .toList(),
    );
  }
}

class CrmReplyPreview {
  final String id;
  final String senderName;
  final String type;
  final String preview;

  const CrmReplyPreview({
    required this.id,
    required this.senderName,
    required this.type,
    required this.preview,
  });

  factory CrmReplyPreview.fromJson(Map<String, dynamic> j) {
    return CrmReplyPreview(
      id: (j['id'] ?? '').toString(),
      senderName: (j['sender_name'] ?? 'Office Staff').toString(),
      type: (j['type'] ?? 'text').toString(),
      preview: (j['preview'] ?? '').toString(),
    );
  }
}

class CrmChatMessage {
  final String id;
  final String roomId;
  final String senderId;
  final String senderName;
  final String type; // text | image | document | audio | system
  final String body;
  final String? attachmentUrl;
  final String? attachmentName;
  final String? attachmentMime;
  final int? attachmentSize;
  final String? replyToId;
  final CrmReplyPreview? replyTo;
  final Map<String, List<String>> reactions;
  final bool deleted;
  final String? createdAt;

  const CrmChatMessage({
    required this.id,
    required this.roomId,
    required this.senderId,
    required this.senderName,
    required this.type,
    required this.body,
    this.attachmentUrl,
    this.attachmentName,
    this.attachmentMime,
    this.attachmentSize,
    this.replyToId,
    this.replyTo,
    required this.reactions,
    required this.deleted,
    this.createdAt,
  });

  CrmChatMessage copyWith({
    Map<String, List<String>>? reactions,
    bool? deleted,
    String? body,
  }) {
    return CrmChatMessage(
      id: id,
      roomId: roomId,
      senderId: senderId,
      senderName: senderName,
      type: deleted == true ? 'text' : type,
      body: body ?? this.body,
      attachmentUrl: deleted == true ? null : attachmentUrl,
      attachmentName: deleted == true ? null : attachmentName,
      attachmentMime: deleted == true ? null : attachmentMime,
      attachmentSize: deleted == true ? null : attachmentSize,
      replyToId: replyToId,
      replyTo: replyTo,
      reactions: reactions ?? this.reactions,
      deleted: deleted ?? this.deleted,
      createdAt: createdAt,
    );
  }

  factory CrmChatMessage.fromJson(Map<String, dynamic> j) {
    final rawReactions = j['reactions'];
    final parsedReactions = <String, List<String>>{};
    if (rawReactions is Map) {
      rawReactions.forEach((k, v) {
        if (v is List) {
          parsedReactions[k.toString()] = v.map((e) => e.toString()).toList();
        }
      });
    }
    return CrmChatMessage(
      id: (j['id'] ?? '').toString(),
      roomId: (j['room_id'] ?? '').toString(),
      senderId: (j['sender_id'] ?? '').toString(),
      senderName: (j['sender_name'] ?? 'Office Staff').toString(),
      type: (j['type'] ?? 'text').toString(),
      body: (j['body'] ?? '').toString(),
      attachmentUrl: j['attachment_url']?.toString(),
      attachmentName: j['attachment_name']?.toString(),
      attachmentMime: j['attachment_mime']?.toString(),
      attachmentSize: (j['attachment_size'] as num?)?.toInt(),
      replyToId: j['reply_to_id']?.toString(),
      replyTo: j['reply_to'] is Map
          ? CrmReplyPreview.fromJson((j['reply_to'] as Map).cast<String, dynamic>())
          : null,
      reactions: parsedReactions,
      deleted: j['deleted'] == true || (j['deleted_at'] != null && j['deleted_at'].toString().isNotEmpty),
      createdAt: j['created_at']?.toString(),
    );
  }
}

class CrmChatMessagesBundle {
  final String roomId;
  final String? maxOtherReadAt;
  final List<CrmChatMessage> messages;

  const CrmChatMessagesBundle({
    required this.roomId,
    required this.messages,
    this.maxOtherReadAt,
  });

  factory CrmChatMessagesBundle.fromJson(Map<String, dynamic> j) {
    final list = j['messages'] is List ? j['messages'] as List : const [];
    return CrmChatMessagesBundle(
      roomId: (j['room_id'] ?? '').toString(),
      maxOtherReadAt: j['max_other_read_at']?.toString(),
      messages: list
          .whereType<Map>()
          .map((m) => CrmChatMessage.fromJson(m.cast<String, dynamic>()))
          .toList(),
    );
  }
}
