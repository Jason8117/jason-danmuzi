// SPEC-SRV-002 M3: which card a sentence is about (AC-005), the intake model fields (REQ-004), the repository's
// guidance and via (REQ-001, REQ-008) and the intake context's memory-only rule (AC-011 d).
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

final _t0 = DateTime.utc(2026, 12, 4, 5);

CallTask task(
  String id, {
  TaskStatus status = TaskStatus.inProgress,
  DateTime? connectedAt,
  List<ApprovalRequest> approvals = const [],
}) => CallTask(
  id: id,
  version: 1,
  targetName: '곳 $id',
  phoneNumber: '010-0000-0000',
  goal: '예약',
  language: CallLanguage.ko,
  requesterName: '김',
  status: status,
  transcript: const [],
  approvals: approvals,
  isSimulated: false,
  createdAt: _t0,
  updatedAt: _t0,
  connectedAt: connectedAt,
);

final approval = ApprovalRequest(
  id: 'a1',
  question: '내일 오후 3시로 확정할까요?',
  status: ApprovalStatus.pending,
  requestedAt: _t0,
  expiresAt: _t0.add(const Duration(seconds: 90)),
  kind: ApprovalKind.bookingConfirm,
  options: const ['오후 4시'],
);

void main() {
  group('pendingFor (AC-005)', () {
    final live = task('t1', connectedAt: _t0);
    final head = ChatApprovalItem(
      taskId: 't1',
      targetName: '곳 t1',
      approval: approval,
    );

    test('an approval card beats a live call', () {
      final choice = pendingFor(
        approvalHead: head,
        requestCard: PendingCardKind.confirm,
        tasks: [live],
        chatTaskIds: {'t1'},
        callGuidanceEnabled: true,
      );
      expect(choice.card, PendingCardKind.approval);
      expect(choice.call, {
        'taskId': 't1',
        'targetName': '곳 t1',
        'approval': {
          'question': '내일 오후 3시로 확정할까요?',
          'kind': 'booking_confirm',
          'options': ['오후 4시'],
        },
      });
    });

    for (final card in [PendingCardKind.confirm, PendingCardKind.countdown]) {
      test('$card during a call keeps the card and adds pending.call', () {
        final choice = pendingFor(
          approvalHead: null,
          requestCard: card,
          tasks: [live],
          chatTaskIds: {'t1'},
          callGuidanceEnabled: true,
        );
        expect(choice.card, card);
        expect(choice.call, {'taskId': 't1', 'targetName': '곳 t1'});
      });
    }

    test('no card during a call is inCall', () {
      final choice = pendingFor(
        approvalHead: null,
        requestCard: PendingCardKind.none,
        tasks: [live],
        chatTaskIds: {'t1'},
        callGuidanceEnabled: true,
      );
      expect(choice.card, PendingCardKind.inCall);
      expect(choice.call?['taskId'], 't1');
    });

    test('two live calls: the one that connected last', () {
      final later = task(
        't2',
        connectedAt: _t0.add(const Duration(minutes: 1)),
      );
      expect(liveChatCall([later, live], {'t1', 't2'})?.id, 't2');
      expect(liveChatCall([live, later], {'t1', 't2'})?.id, 't2');
    });

    test(
      'not a chat task, not in progress, or no call_guidance: no pending.call',
      () {
        expect(
          pendingFor(
            approvalHead: null,
            requestCard: PendingCardKind.none,
            tasks: [live],
            chatTaskIds: const {},
            callGuidanceEnabled: true,
          ).card,
          PendingCardKind.none,
        );
        expect(
          pendingFor(
            approvalHead: null,
            requestCard: PendingCardKind.none,
            tasks: [task('t1', status: TaskStatus.ringing)],
            chatTaskIds: {'t1'},
            callGuidanceEnabled: true,
          ).call,
          isNull,
        );
        final old = pendingFor(
          approvalHead: null,
          requestCard: PendingCardKind.confirm,
          tasks: [live],
          chatTaskIds: {'t1'},
          callGuidanceEnabled: false,
        );
        expect(old.card, PendingCardKind.confirm);
        expect(old.call, isNull);
      },
    );

    test('intakeContextFor carries pending.call', () {
      final context = intakeContextFor(
        entries: const [],
        pendingCard: PendingCardKind.inCall,
        call: {'taskId': 't1', 'targetName': '곳 t1'},
      );
      expect((context['pending'] as Map)['card'], 'inCall');
      expect((context['pending'] as Map)['call'], {
        'taskId': 't1',
        'targetName': '곳 t1',
      });
    });
  });

  group('IntakeResult (REQ-004)', () {
    test('reads the new intents and the approval decision', () {
      expect(
        IntakeResult.fromJson({'intent': 'call_guidance'}).intent,
        ChatIntent.callGuidance,
      );
      expect(
        IntakeResult.fromJson({'intent': 'call_hangup'}).intent,
        ChatIntent.callHangup,
      );
      final reply = IntakeResult.fromJson({
        'intent': 'approval_reply',
        'approvalReply': {'decision': 'condition'},
      });
      expect(reply.intent, ChatIntent.approvalReply);
      expect(reply.approvalDecision, ApprovalReplyDecision.condition);
      expect(
        IntakeResult.fromJson({
          'intent': 'approval_reply',
          'approvalReply': {'decision': 'maybe'},
        }).approvalDecision,
        ApprovalReplyDecision.other,
      );
      expect(
        IntakeResult.fromJson({'intent': 'chitchat', 'approvalReply': null})
            .approvalDecision,
        isNull,
      );
    });
  });

  group('CallsRepository (REQ-001, REQ-008)', () {
    late List<http.Request> requests;
    late http.Response Function(http.Request) answer;
    final taskJson = {
      'id': 't1',
      'version': 1,
      'targetName': 'a',
      'phoneNumber': '+8221110000',
      'goal': 'g',
      'language': 'ko',
      'status': 'in_progress',
      'transcript': <Object>[],
      'approvals': <Object>[],
      'createdAt': '2026-12-01T05:00:00Z',
      'updatedAt': '2026-12-01T05:00:00Z',
    };
    CallsRepository repo() => CallsRepository(
      ApiClient(
        baseUrl: 'http://server.test',
        token: 't',
        client: MockClient((request) async {
          requests.add(request);
          return answer(request);
        }),
      ),
    );
    setUp(() {
      requests = [];
      answer = (_) => http.Response(jsonEncode(taskJson), 200);
    });

    test('guidance posts the sentence and reads the delivery', () async {
      answer = (_) => http.Response.bytes(
        utf8.encode(
          jsonEncode({
            ...taskJson,
            'guidance': {
              'id': 'g1',
              'text': '주차',
              'delivery': 'queued',
              'at': '2026-12-01T05:00:00Z',
            },
          }),
        ),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
      final result = await repo().guidance('t1', '주차 물어봐 줘');
      expect(result.delivery, GuidanceDelivery.queued);
      expect(result.task.id, 't1');
      expect(requests.single.url.path, '/v1/tasks/t1/guidance');
      expect(jsonDecode(requests.single.body), {'text': '주차 물어봐 줘'});
    });

    test('guidance errors keep their code and status', () async {
      answer = (_) => http.Response(
        jsonEncode({'error': 'guidance_limit', 'message': 'x'}),
        429,
      );
      await expectLater(
        repo().guidance('t1', '주차'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'guidance_limit')
              .having((e) => e.statusCode, 's', 429),
        ),
      );
    });

    test('an AI decision carries via ai and never a comment; a button decision keeps its comment', () async {
      await repo().decide(
        't1',
        'a1',
        approve: true,
        comment: '남편한테는 말하지 마',
        via: ApprovalVia.ai,
      );
      expect(jsonDecode(requests.last.body), {
        'decision': 'approve',
        'via': 'ai',
      });
      await repo().decide('t1', 'a1', approve: false, comment: '4시 이후로');
      expect(jsonDecode(requests.last.body), {
        'decision': 'reject',
        'comment': '4시 이후로',
      });
    });
  });
}
