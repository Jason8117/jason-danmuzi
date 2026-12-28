/// Kolbi core: the headless, pure Dart part of the app (SPEC-MODULE-001).
library;

export 'src/approval_comment.dart'
    show
        kMaxApprovalCommentCodePoints,
        kApprovalCommentCounterFrom,
        kApprovalQuickReplies,
        codePointLength,
        truncateToCodePoints,
        withQuickReply,
        hasSensitiveDigits,
        isPhoneToken;
export 'src/autopilot/autopilot.dart'
    show
        CallStartMode,
        autoDialCountdown,
        AutoDialOrigin,
        AutoDialStart,
        isPracticeServer,
        autoDialReady,
        autoPickFor,
        newCallRequestFor;
export 'src/chat/chat_approval.dart'
    show
        ChatApprovalItem,
        chatApprovalQueue,
        DeviceApprovalCommand,
        kSpokenApprovePrefixes,
        kSpokenApproveStems,
        kSpokenApproveTails,
        deviceApprovalCommandFor,
        SpokenApproveGate,
        spokenApproveGate,
        approvalAmountLabel;
export 'src/chat/chat_approval_reply.dart'
    show
        ApprovalReplyAction,
        ApprovalReplyApprove,
        ApprovalReplyReject,
        ApprovalReplyCondition,
        ApprovalReplySay,
        ApprovalReplyDrop,
        ApprovalReplyText,
        kAiApproveConfidence,
        kAiRejectConfidence,
        approvalReplyActionFor;
export 'src/chat/chat_commands.dart'
    show
        fallbackApprovalNotice,
        ChatCommand,
        ChatCancel,
        ChatEdit,
        ChatStart,
        ChatSave,
        ChatPick,
        ChatAskReason,
        ChatAsk,
        NotACommand,
        chatCommandFor,
        ExactCommand,
        exactChatCommandFor;
export 'src/chat/chat_context.dart'
    show
        PendingCardKind,
        IntakePendingChoice,
        liveChatCall,
        pendingFor,
        attachmentFlowFor,
        attachmentHistoryLine,
        intakeContextFor,
        lookupCandidatesFrom,
        personNamesFor,
        conversationContextFor,
        conversationHistoryItems,
        resultHistoryLine;
export 'src/chat/conversation_carry.dart'
    show ConversationCarry, carryChars, carryToSend;
export 'src/memory/memory.dart'
    show
        memoryItemLimit,
        memoryTextChars,
        memoryRunItems,
        MemoryCategory,
        MemorySource,
        MemoryItem,
        MemoryState,
        MemoryRejection,
        MemoryChange,
        MemorySaved,
        MemoryRejected,
        memoryTextRejection,
        MemoryStore,
        InMemoryMemoryStore,
        memoryForIntake,
        memoryUsedItems,
        memoryForRun;
export 'src/memory/sensitive_memory.dart'
    show SensitiveReason, sensitiveMemoryReason;
export 'src/models/lookup_models.dart'
    show
        LookupKind,
        LookupNotice,
        LookupActionKind,
        LookupSource,
        LookupCandidate,
        LookupNextAction,
        LookupResult,
        withoutTrackingValues;
export 'src/chat/follow_up_chips.dart'
    show
        FollowUpChip,
        FollowUpReminder,
        followUpFixedLabel,
        followUpChipLimit,
        followUpChipsFor;
export 'src/chat/pinned_status.dart' show ChatPinnedStatus, chatPinnedStatus;
export 'src/chat/chat_entries.dart'
    show
        chatSchemaVersion,
        ChatEntry,
        StoredChatEntry,
        UserSaid,
        AssistantSaid,
        SummaryKind,
        Summary,
        ChatTaskStatus,
        LookupAnswer,
        ChatRoutine,
        MemoryNote,
        MemoryNoteKind,
        UserAttachment,
        AttachmentReading,
        AttachmentReadingItem,
        MailLookupResult,
        ChatRun,
        ChatRunStep,
        ChatRunRecord,
        chatRunRecordLimit,
        Working,
        ChatPromptKind,
        PendingEntry,
        ProfilePrompt,
        ConfirmPrompt,
        CountdownPrompt,
        PlacesPrompt,
        ContactPickPrompt,
        ChatCandidate,
        ChatPrompt;
export 'src/chat/chat_attachments.dart'
    show
        AttachmentKind,
        attachmentMegabyte,
        attachmentMaxCount,
        attachmentSendCap,
        attachmentFolderCap,
        ChatAttachment,
        isAttachmentFileName,
        attachmentKindOf,
        attachmentSizeLabel,
        attachmentCapFor,
        AttachmentRefusal,
        attachmentRefusal,
        attachmentFileName,
        attachmentFilesToSweep;
export 'src/chat/chat_entities.dart'
    show ChatEntityKind, ChatEntity, chatEntitiesFor;
export 'src/chat/chat_entity_source.dart' show entitiesForText;
export 'src/chat/chat_layout.dart'
    show
        ChatSide,
        ChatGroupPosition,
        ChatThreadItem,
        ChatDayItem,
        ChatTimeDivider,
        ChatEntryItem,
        chatClockLabel,
        chatThreadItems,
        ChatTaskPhase,
        ChatResultTone,
        ChatTaskCard,
        chatElapsedLabel,
        chatTaskCardOf,
        failureReasonText;
export 'src/chat/attachment_readable.dart'
    show
        AttachmentSkip,
        ReadableAttachment,
        attachmentReadable,
        attachmentReadPlan,
        sniffAttachmentMime,
        gifFrameCountOf,
        maskPhonesForStorage;
export 'src/models/attachment_read_models.dart'
    show AttachmentReadItem, AttachmentReadResult;
export 'src/chat/chat_retention.dart'
    show
        ChatRetention,
        chatEntryLimit,
        chatTextLimit,
        chatRecordByteLimit,
        maskForStorage,
        maskCardNumbersForDisplay,
        sanitizeForStorage,
        entriesToKeep,
        chatDayOf,
        entriesOnDay,
        chatDayLabel,
        chatDayShortLabel;
export 'src/chat/conversation_store.dart'
    show
        ConversationStore,
        ChatArchive,
        ChatRecordState,
        ChatRecordRead,
        decodeChatRecord,
        encodeChatRecord,
        limitForStorage,
        appendForStorage,
        replaceForStorage,
        importForStorage,
        MemoryConversationStore;
export 'src/connections/busy_times.dart'
    show
        TimeRange,
        CalendarEventView,
        busyWindow,
        busyMaxRanges,
        busyMaxRangeLength,
        busyRangesFor,
        dedupeEvents,
        overlapping;
export 'src/connections/calendar_draft.dart'
    show
        calendarDraftNote,
        CalendarEventDraft,
        calendarEventDraftFor,
        mailEventDraftFor,
        calendarDraftTimeLabel;
export 'src/connections/connection.dart'
    show
        ConnectionId,
        ConnectionGroup,
        ConnectionStatus,
        PermissionView,
        GoogleCheck,
        connectionStateFor,
        googleCalendarStateFor,
        mailStateFor,
        mailConsentVersion,
        outlookCalendarConsentVersion,
        calendarConsentVersion,
        contactsConsentVersion,
        locationConsentVersion,
        consentVersionFor,
        ConnectionInfo,
        deviceMailNotice,
        connectionInfoOf,
        lastUsedLabel;
export 'src/connections/map_links.dart'
    show MapApp, MapPlatform, webMapLinkFor, mapLinkFor, kakaoPlaceIdFor;
export 'src/chat/run_gate.dart'
    show
        RunConfirmGate,
        runConfirmGate,
        ContactLookupKind,
        ContactLookup,
        contactLookupFor,
        RunSlot,
        runSlotOf,
        runHasLiveCall,
        runCancelText,
        runStepNote,
        runReplanNote;
export 'src/data/runs_repository.dart'
    show
        RunsEvent,
        RunsSnapshot,
        RunUpdated,
        RunDeleted,
        RunPlanChanged,
        RunDecision,
        RunCreateBody,
        runSaidChars,
        RunsRepository;
export 'src/models/agent_models.dart'
    show
        RiskLevel,
        siteNameOf,
        RunStatus,
        RunStepStatus,
        RunPhoneSource,
        RecordActor,
        PhoneChoice,
        PhoneConfirm,
        StepConfirm,
        RunStartPreview,
        RunStep,
        RunRecord,
        AgentRun,
        RunSourceKind,
        RunCellCheck,
        RunEvidence,
        RunCell,
        RunComparisonRow,
        RunComparison,
        RunSource;
export 'src/chat/run_record_lines.dart' show runRecordLines;
export 'src/chat/run_web.dart'
    show
        isWebStepLine,
        runUrlHost,
        runWebStepLine,
        runLoginNote,
        runSummaryNumbersNote,
        runSummaryHasNumbers,
        runWebFailureReason,
        runStepFailureCode,
        runWebStepState,
        runOpenableLink,
        runSearchBasisNote,
        RunTextEvidence,
        parseRunTextEvidence,
        runEvidenceIsPicture;
export 'src/data/calls_repository.dart'
    show
        CallsEvent,
        TasksSnapshot,
        TaskUpdated,
        TaskDeleted,
        CallsRepository,
        GuidanceDelivery,
        GuidanceResult,
        ApprovalVia;
export 'src/data/places_repository.dart' show PlacesRepository;
export 'src/data/routines_repository.dart'
    show RoutinesEvent, RoutineUpdated, RoutineDeleted, RoutinesRepository;
export 'src/follow_up.dart'
    show
        seoulOffset,
        defaultAppointmentLength,
        buildShareText,
        offersCalendarDraft,
        appointmentTitleOf,
        appointmentEndOf,
        buildCalendarDraft,
        buildDraftIcs;
export 'src/format/formatters.dart'
    show formatPhone, formatDuration, formatRelative, formatClock;
export 'src/format/korean_particle.dart'
    show withSubjectParticle, withObjectParticleKo;
export 'src/format/seoul_time.dart'
    show
        scheduledLabel,
        scheduledLongLabel,
        QuietHour,
        quietHourOf,
        seoulToUtc,
        seoulIsoOf,
        scheduleMinLead,
        scheduleHorizon,
        ScheduleRange,
        scheduleRangeOf;
export 'src/contacts/contact_match.dart'
    show
        DeviceContact,
        ContactCandidate,
        maxContactCandidates,
        matchContacts,
        maskPhoneMiddle;
export 'src/kinds/call_kind.dart' show CallTaskKind;
export 'src/kinds/reminder_kind.dart' show ReminderTaskKind, kReminderKindId;
export 'src/kinds/task_kind.dart'
    show
        TaskKindDescriptor,
        kCallKindId,
        DuplicateTaskKindError,
        UnknownTaskKind,
        TaskKindCatalog;
export 'src/models/call_models.dart'
    show
        CallLanguage,
        TaskStatus,
        Speaker,
        ApprovalStatus,
        OutcomeResult,
        OutcomeSource,
        TranscriptEntry,
        CallPlan,
        ApprovalRequest,
        CallOutcome,
        Appointment,
        FollowUpKind,
        NextAction,
        CallTask,
        AutoStartBlocked,
        NewCallRequest,
        ServerInfo,
        ApprovalKind,
        newIdempotencyKey;
export 'src/models/counterparties.dart'
    show normalizeName, Counterparty, recentCounterparties;
export 'src/models/intake_models.dart'
    show
        PhoneSource,
        IntakeSource,
        TargetKind,
        PlanDraft,
        IntakeResult,
        IntakeMemoryCandidate,
        ChatIntent,
        IntentSource,
        CardActionKind,
        CardAction,
        ApprovalReplyDecision,
        Clarify,
        goalWithConditions;
export 'src/mail/html_text.dart' show htmlToText;
export 'src/models/mail_models.dart'
    show
        MailAccountKind,
        MailQuery,
        mailQueryMaxKeywords,
        mailQueryMaxDays,
        clampMailQuery,
        gmailQ,
        graphSearch,
        mailMatchesQuery,
        MailMessage,
        mailBatchSize,
        mailRequestChars,
        clampMailRequest,
        mailBodyChars,
        mailBatchChars,
        prepareMailBatch,
        MailSource,
        MailItem,
        MailReading,
        stripContactLike,
        mailHistoryChars,
        mailItemTimeLabel,
        mailHistoryLine;
export 'src/models/place_models.dart'
    show
        PlacePhoneCheck,
        PlaceSearchSource,
        Place,
        PlaceSearchResult,
        PlaceSearchStart,
        PlaceKeywordFrom,
        PlaceRelevance;
export 'src/models/routine_models.dart'
    show RoutineFreq, RoutineSchedule, Routine, RoutineDraft, RoutinePatch;
export 'src/auth/auth_client.dart';
export 'src/auth/auth_token_provider.dart';
export 'src/auth/secret_store.dart';
export 'src/auth/session.dart';
export 'src/network/api_client.dart'
    show ApiException, ApiClient, LiveTarget, apiErrorText;
export 'src/network/live_channel.dart'
    show LiveStatus, LiveConnection, LiveChannel;
export 'src/places/place_intent.dart' show placeSearchStartFor;
export 'src/routines/alarm_plan.dart'
    show
        AlarmRepeatKind,
        AlarmRepeat,
        AlarmRequest,
        maxAlarmRequests,
        alarmPlanFor,
        callNoticeFirstId,
        callNoticeLastId,
        callNoticeIdFor,
        maxCallNotices,
        ScheduledCallNotice,
        callNoticeBody,
        callNoticePlanFor,
        routineGroupOrder;
export 'src/routines/next_occurrence.dart' show nextOccurrence, nextOccurrences;
export 'src/routines/open_url.dart'
    show OpenUrlVerdict, OpenUrlCheck, deniedOpenUrlSchemes, openUrlCheck;
export 'src/routines/reminder_intent.dart' show reminderDraftFor;
export 'src/routines/reminder_text.dart'
    show
        ReminderText,
        reminderBody,
        clockLabel,
        reminderTextFor,
        scheduleLabel,
        koreanWeekdayNames,
        maskedForLockScreen;
export 'src/tasks/task_groups.dart'
    show TaskGroups, isApprovalRequest, groupTasks, HistoryDay, groupHistory;
export 'src/tasks/task_steps.dart'
    show TaskStepId, TaskStepState, TaskStep, taskSteps;
