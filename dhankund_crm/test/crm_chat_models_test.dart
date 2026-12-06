import 'package:flutter_test/flutter_test.dart';
import 'package:dhankund_crm/crm_chat_models.dart';

void main() {
  group('CRM Office Chat models', () {
    test('CrmChatRoomSummary parses direct and group rooms accurately', () {
      final group = CrmChatRoomSummary.fromJson({
        'id': 'grp_1',
        'type': 'group',
        'name': 'Sales Operations',
        'description': 'Internal updates',
        'my_role': 'admin',
        'member_count': 6,
        'unread_count': 3,
        'last_message_text': 'Please share login file',
      });
      expect(group.isGroup, isTrue);
      expect(group.memberCount, 6);
      expect(group.unreadCount, 3);
      expect(group.myRole, 'admin');
    });

    test('CrmChatMessage parses replies, reactions, and copyWith deletion', () {
      final msg = CrmChatMessage.fromJson({
        'id': 'm1',
        'room_id': 'grp_1',
        'sender_id': 'u1',
        'sender_name': 'Ravi',
        'type': 'document',
        'body': 'Attached bank sheet',
        'attachment_url': '/api/v1/download/crm_chat%2Fgrp_1%2Fsheet.pdf',
        'attachment_name': 'sheet.pdf',
        'reply_to': {
          'id': 'm0',
          'sender_name': 'Admin',
          'type': 'text',
          'preview': 'Send latest sheet',
        },
        'reactions': {
          '👍': ['u1', 'u2'],
        },
        'deleted': false,
      });

      expect(msg.replyTo?.senderName, 'Admin');
      expect(msg.reactions['👍'], ['u1', 'u2']);

      final deleted = msg.copyWith(deleted: true, body: 'This message was deleted');
      expect(deleted.deleted, isTrue);
      expect(deleted.attachmentUrl, isNull);
      expect(deleted.type, 'text');
    });
  });
}
