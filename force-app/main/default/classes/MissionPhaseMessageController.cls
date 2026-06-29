/**
 * Messagerie phase Avocat — API gestionnaire
 * GET/POST /missions/phases/{phaseId}/messages — PUT /missions/messages/{msgId}
 * Echange__c.Mission__c = Id Salesforce de la mission-phase (enfant).
 */
public without sharing class MissionPhaseMessageController {

    private static final String NAMED_CREDENTIAL = 'callout:Gestionnaire_Auto_Missionnement';
    private static final Integer MAX_REPLAY_PER_REQUEST = 20;

    public class MessageDto {
        @AuraEnabled public Integer id;
        @AuraEnabled public String sfExchangeId;
        @AuraEnabled public String content;
        @AuraEnabled public String senderName;
        @AuraEnabled public String senderRole;
        @AuraEnabled public String sentAt;
        @AuraEnabled public String tag;
        @AuraEnabled public Boolean isRead;
        @AuraEnabled public Boolean isMine;
        @AuraEnabled public Boolean deliveredToGestionnaire;
        @AuraEnabled public String deliveryStatus;
        @AuraEnabled public String deliveryError;
    }

    public class MessagingGateDto {
        @AuraEnabled public Boolean messagingEnabled;
        @AuraEnabled public String disabledMessage;
        @AuraEnabled public String typePrestataire;
        @AuraEnabled public String phaseIdGestionnaire;
    }

    private class PhaseCtx {
        Id salesforceId;
        String apiPhaseId;
        String typePrestataire;
    }

    @AuraEnabled(cacheable=true)
    public static MessagingGateDto getMessagingGate(String phaseMissionId) {
        MessagingGateDto gate = new MessagingGateDto();
        gate.messagingEnabled = false;
        gate.disabledMessage = 'Messagerie indisponible pour cette phase.';

        Mission__c m = loadPhaseMissionForGate(phaseMissionId);
        if (m == null) {
            return gate;
        }
        gate.typePrestataire = m.Type_Prestataire__c;
        gate.phaseIdGestionnaire = MissionPhaseMessagingUtil.resolveApiPhaseId(m);

        if (!MissionPhaseMessagingUtil.isPhaseMissionRecord(m)) {
            gate.disabledMessage =
                'Cet enregistrement n\'est pas une phase de mission (ParentId__c manquant).';
            return gate;
        }

        gate.messagingEnabled = MissionPhaseMessagingUtil.canUsePhaseMessaging(m);
        if (gate.messagingEnabled) {
            gate.disabledMessage = null;
            return gate;
        }

        if (String.isNotBlank(gate.phaseIdGestionnaire)) {
            gate.disabledMessage = 'Messagerie indisponible pour cette phase.';
        } else {
            gate.disabledMessage =
                'Phase non enregistrée côté gestionnaire : renseignez Phase_Id__c après création de la phase pour activer la messagerie.';
        }
        return gate;
    }

    @AuraEnabled(cacheable=false)
    public static List<MessageDto> getMessages(String phaseMissionId) {
        PhaseCtx ctx = resolveContext(phaseMissionId);
        if (!MissionPhaseEchangeLocalService.isAvailable()) {
            throw new AuraHandledException('Historique messagerie indisponible (objet Echange__c).');
        }

        List<MessageDto> local = loadLocalMessages(ctx.salesforceId);
        if (String.isBlank(ctx.apiPhaseId)) {
            return local;
        }

        try {
            List<MessageDto> apiSnapshot = fetchApiMessagesSnapshot(ctx);
            syncInboundFromApi(ctx, apiSnapshot);
            scheduleReplayIfPending(ctx.salesforceId);
            List<MessageDto> refreshed = loadLocalMessages(ctx.salesforceId);
            return appendApiOnlyMessages(refreshed, apiSnapshot);
        } catch (Exception e) {
            return loadLocalMessages(ctx.salesforceId);
        }
    }

    @AuraEnabled
    public static MessageDto sendMessage(String phaseMissionId, String content, String tag) {
        if (String.isBlank(content) || String.isBlank(tag)) {
            throw new AuraHandledException('Contenu et tag obligatoires.');
        }
        PhaseCtx ctx = resolveContext(phaseMissionId);

        MessageDto pending;
        try {
            pending = MissionPhaseEchangeLocalService.createOutboundPending(
                ctx.salesforceId,
                content.trim(),
                tag.trim()
            );
        } catch (MissionEchangeException e) {
            throw new AuraHandledException(e.getMessage());
        }

        if (String.isBlank(ctx.apiPhaseId)) {
            return pending;
        }

        MissionPhaseMessageReplayQueueable.enqueueForPhaseMission(ctx.salesforceId);
        Id echangeId = parseEchangeId(pending.sfExchangeId);
        MessageDto refreshed = refreshExchangeDto(echangeId, pending);
        return refreshed != null ? refreshed : pending;
    }

    @AuraEnabled
    public static MessageDto syncPendingOutbound(String phaseMissionId, String echangeRecordId) {
        PhaseCtx ctx = resolveContext(phaseMissionId);
        Id echangeId = parseEchangeId(echangeRecordId);
        MessageDto fallback = echangeId != null
            ? MissionPhaseEchangeLocalService.getById(echangeId)
            : null;

        if (String.isBlank(ctx.apiPhaseId)) {
            return fallback;
        }

        try {
            replayPendingForPhaseMission(ctx.salesforceId);
        } catch (Exception e) {
            if (echangeId != null) {
                MissionPhaseEchangeLocalService.recordSyncAttemptFailure(
                    echangeId,
                    e instanceof AuraHandledException ? e.getMessage() : e.getMessage()
                );
            }
        }

        MessageDto refreshed = refreshExchangeDto(echangeId, fallback);
        return refreshed != null ? refreshed : fallback;
    }

    @AuraEnabled
    public static void markMessageRead(
        String phaseMissionId,
        Integer messageId,
        String echangeRecordId
    ) {
        if (String.isNotBlank(echangeRecordId)) {
            MissionPhaseEchangeLocalService.markRead((Id) echangeRecordId);
            return;
        }
        if (messageId == null) {
            throw new AuraHandledException('messageId requis.');
        }
        resolveContext(phaseMissionId);
        Map<String, Object> body = new Map<String, Object>{ 'isRead' => true };
        HttpResponse res = sendRequest(
            'PUT',
            'missions/messages/' + messageId,
            JSON.serialize(body)
        );
        if (res.getStatusCode() < 200 || res.getStatusCode() >= 300) {
            throw new AuraHandledException(httpError(res));
        }
    }

    public static Integer replayPendingForPhaseMission(Id phaseMissionSfId) {
        PhaseCtx ctx = buildReplayContext(phaseMissionSfId);
        if (ctx == null) {
            return 0;
        }
        return replayPendingLocalExchanges(ctx);
    }

    private static PhaseCtx resolveContext(String phaseMissionId) {
        Id mid = parseSalesforceId(phaseMissionId);
        if (mid == null) {
            throw new AuraHandledException('Identifiant phase invalide.');
        }
        if (currentAccountId() == null) {
            throw new AuraHandledException('Utilisateur sans compte prestataire associé.');
        }

        Mission__c m = loadPhaseMissionForPortalUser(mid);
        if (m == null) {
            throw new AuraHandledException('Phase introuvable ou accès refusé.');
        }
        if (!MissionPhaseMessagingUtil.isPhaseMissionRecord(m)) {
            throw new AuraHandledException(
                'Messagerie phase : enregistrement sans mission parente (ParentId__c).'
            );
        }

        PhaseCtx ctx = new PhaseCtx();
        ctx.salesforceId = m.Id;
        ctx.apiPhaseId = MissionPhaseMessagingUtil.resolveApiPhaseId(m);
        ctx.typePrestataire = m.Type_Prestataire__c;

        if (String.isBlank(ctx.apiPhaseId) && !MissionPhaseEchangeLocalService.isAvailable()) {
            throw new AuraHandledException(
                'Phase non synchronisée avec le gestionnaire (Phase_Id__c manquant).'
            );
        }
        return ctx;
    }

    private static Mission__c loadPhaseMissionForGate(String phaseMissionId) {
        Id mid = parseSalesforceId(phaseMissionId);
        if (mid == null) {
            return null;
        }
        if (currentAccountId() == null) {
            return null;
        }
        return loadPhaseMissionForPortalUser(mid);
    }

    private static Mission__c loadPhaseMissionForPortalUser(Id mid) {
        if (mid == null) {
            return null;
        }
        List<String> fields = new List<String>{
            'Id',
            'Prestataire__c',
            'Type_Prestataire__c',
            'ParentId__c'
        };
        if (MissionPhaseMessagingUtil.phaseFieldAvailable()) {
            fields.add(MissionPhaseMessagingUtil.PHASE_FIELD);
        }
        String q =
            'SELECT ' +
            String.join(fields, ', ') +
            ' FROM Mission__c WHERE Id = :mid LIMIT 1';
        List<Mission__c> rows = (List<Mission__c>) Database.queryWithBinds(
            q,
            new Map<String, Object>{ 'mid' => mid },
            AccessLevel.SYSTEM_MODE
        );
        return rows.isEmpty() ? null : rows[0];
    }

    private static PhaseCtx buildReplayContext(Id phaseMissionSfId) {
        if (phaseMissionSfId == null) {
            return null;
        }
        Mission__c m = loadPhaseMissionForPortalUser(phaseMissionSfId);
        if (m == null || !MissionPhaseMessagingUtil.canUsePhaseMessaging(m)) {
            return null;
        }
        PhaseCtx ctx = new PhaseCtx();
        ctx.salesforceId = m.Id;
        ctx.apiPhaseId = MissionPhaseMessagingUtil.resolveApiPhaseId(m);
        return ctx;
    }

    private static List<MessageDto> loadLocalMessages(Id phaseMissionSfId) {
        try {
            return MissionPhaseEchangeLocalService.getMessages(phaseMissionSfId);
        } catch (MissionEchangeException e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    private static void scheduleReplayIfPending(Id phaseMissionSfId) {
        if (phaseMissionSfId == null || !MissionPhaseEchangeLocalService.isAvailable()) {
            return;
        }
        if (!MissionPhaseEchangeLocalService.listOutboundPending(phaseMissionSfId).isEmpty()) {
            MissionPhaseMessageReplayQueueable.enqueueForPhaseMission(phaseMissionSfId);
        }
    }

    private static void syncInboundFromApi(PhaseCtx ctx, List<MessageDto> apiMessages) {
        if (ctx == null || ctx.salesforceId == null || apiMessages == null) {
            return;
        }
        for (MessageDto api : apiMessages) {
            if (api == null || !isGestionnaireApiMessage(api) || String.isBlank(api.content)) {
                continue;
            }
            try {
                MissionPhaseEchangeLocalService.createInboundSynced(
                    ctx.salesforceId,
                    api.content.trim(),
                    api.tag,
                    api.senderName,
                    api.id,
                    api.sentAt
                );
            } catch (Exception e) {
                // non bloquant
            }
        }
    }

    private static List<MessageDto> appendApiOnlyMessages(
        List<MessageDto> local,
        List<MessageDto> apiMessages
    ) {
        List<MessageDto> merged = new List<MessageDto>();
        if (local != null) {
            merged.addAll(local);
        }
        if (apiMessages == null) {
            return sortMessagesBySentAt(merged);
        }
        for (MessageDto api : apiMessages) {
            if (api == null || !isGestionnaireApiMessage(api)) {
                continue;
            }
            if (isApiMessageAlreadyLocal(local, api)) {
                continue;
            }
            prepareGestionnaireDisplayDto(api);
            merged.add(api);
        }
        return sortMessagesBySentAt(merged);
    }

    private static Boolean isApiMessageAlreadyLocal(List<MessageDto> local, MessageDto api) {
        if (local == null || api == null || local.isEmpty()) {
            return false;
        }
        for (MessageDto loc : local) {
            if (loc == null || loc.isMine == true) {
                continue;
            }
            if (api.id != null && loc.id != null && api.id == loc.id) {
                return true;
            }
            if (String.isNotBlank(api.content)
                && String.isNotBlank(loc.content)
                && api.content.trim().equalsIgnoreCase(loc.content.trim())) {
                return true;
            }
        }
        return false;
    }

    private static void prepareGestionnaireDisplayDto(MessageDto api) {
        if (api == null) {
            return;
        }
        api.isMine = false;
        api.senderRole = String.isNotBlank(api.senderRole) ? api.senderRole : 'GESTIONNAIRE';
        if (String.isBlank(api.senderName)) {
            api.senderName = 'Gestionnaire';
        }
        api.deliveredToGestionnaire = true;
        api.deliveryStatus = MissionEchangeLocalService.SYNC_SYNCED;
        api.deliveryError = null;
    }

    private static Boolean isGestionnaireApiMessage(MessageDto api) {
        if (api == null) {
            return false;
        }
        if (isPrestataireMessage(api.senderRole)) {
            return false;
        }
        return true;
    }

    private static List<MessageDto> fetchApiMessagesSnapshot(PhaseCtx ctx) {
        List<MessageDto> out = new List<MessageDto>();
        try {
            HttpResponse getRes = tryPhaseMessagesRequest('GET', ctx, null);
            if (getRes != null && getRes.getStatusCode() >= 200 && getRes.getStatusCode() < 300) {
                for (MessageDto dto : mapMessages(getRes.getBody())) {
                    if (dto != null && isGestionnaireApiMessage(dto)) {
                        prepareGestionnaireDisplayDto(dto);
                        out.add(dto);
                    }
                }
            }
        } catch (Exception e) {
            // API indisponible
        }
        return out;
    }

    private static Integer replayPendingLocalExchanges(PhaseCtx ctx) {
        Integer syncedCount = 0;
        if (ctx == null || String.isBlank(ctx.apiPhaseId) || !MissionPhaseEchangeLocalService.isAvailable()) {
            return syncedCount;
        }

        List<SObject> pending = MissionPhaseEchangeLocalService.listOutboundPending(ctx.salesforceId);
        if (pending.isEmpty()) {
            return syncedCount;
        }

        User u;
        try {
            u = [SELECT Name FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
        } catch (Exception e) {
            u = null;
        }
        String defaultSender = u != null && String.isNotBlank(u.Name) ? u.Name : 'Prestataire';
        Integer replayed = 0;

        List<MessageDto> apiSnapshot = fetchApiMessagesSnapshot(ctx);
        List<PendingReplayOutcome> outcomes = new List<PendingReplayOutcome>();

        for (SObject row : pending) {
            if (replayed >= MAX_REPLAY_PER_REQUEST) {
                break;
            }
            Id echangeId = (Id) row.get('Id');
            String senderName = resolveSenderNameForReplay(row, defaultSender);
            String content = exchangeContent(row);
            if (String.isBlank(content)) {
                continue;
            }
            String contentTrimmed = content.trim();
            String tagNorm = normalizeTagForApi(extractTagFromExchange(row));
            if (String.isBlank(tagNorm)) {
                tagNorm = 'INFORMATION';
            }

            PendingReplayOutcome outcome = new PendingReplayOutcome();
            outcome.echangeId = echangeId;
            MessageDto localDto = buildLocalDtoFromExchange(row, contentTrimmed, tagNorm);

            if (hasDeliveredApiEquivalent(apiSnapshot, localDto)) {
                outcome.markSynced = true;
                outcome.apiMessageId = resolveApiIdFromEquivalent(apiSnapshot, localDto);
                outcomes.add(outcome);
                replayed++;
                continue;
            }

            try {
                HttpResponse res = tryPhaseMessagesRequest(
                    'POST',
                    ctx,
                    buildPostMessageBody(ctx, contentTrimmed, tagNorm, senderName)
                );
                if (res != null && res.getStatusCode() >= 200 && res.getStatusCode() < 300) {
                    MessageDto fromPost = parsePostMessageResponse(res.getBody(), contentTrimmed);
                    if (fromPost != null) {
                        outcome.markSynced = true;
                        outcome.apiMessageId = fromPost.id;
                        apiSnapshot.add(fromPost);
                    }
                }
            } catch (AuraHandledException e) {
                outcome.errorMessage = e.getMessage();
            }

            outcomes.add(outcome);
            replayed++;
        }

        for (PendingReplayOutcome outcome : outcomes) {
            if (outcome.markSynced == true) {
                MissionPhaseEchangeLocalService.markSynced(outcome.echangeId, outcome.apiMessageId);
                syncedCount++;
            } else if (String.isNotBlank(outcome.errorMessage)) {
                MissionPhaseEchangeLocalService.recordSyncAttemptFailure(
                    outcome.echangeId,
                    outcome.errorMessage
                );
            }
        }

        return syncedCount;
    }

    private class PendingReplayOutcome {
        Id echangeId;
        Integer apiMessageId;
        Boolean markSynced;
        String errorMessage;
    }

    private static Map<String, Object> buildPostMessageBody(
        PhaseCtx ctx,
        String content,
        String tag,
        String senderName
    ) {
        Integer phaseIdNum = 0;
        if (String.isNotBlank(ctx.apiPhaseId)) {
            try {
                phaseIdNum = Integer.valueOf(ctx.apiPhaseId);
            } catch (Exception e) {
                try {
                    phaseIdNum = Decimal.valueOf(ctx.apiPhaseId).intValue();
                } catch (Exception e2) {
                    phaseIdNum = 0;
                }
            }
        }
        return new Map<String, Object>{
            'id' => 0,
            'phaseId' => phaseIdNum,
            'missionId' => 0,
            'content' => content,
            'tag' => tag,
            'sentAt' => Datetime.now().formatGmt('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\''),
            'isRead' => false,
            'read' => false,
            'senderName' => senderName,
            'senderRole' => 'PRESTATAIRE',
            'attachments' => new List<Object>(),
            'attachmentIds' => new List<Object>()
        };
    }

    private static HttpResponse tryPhaseMessagesRequest(
        String method,
        PhaseCtx ctx,
        Map<String, Object> postBody
    ) {
        if (ctx == null || String.isBlank(ctx.apiPhaseId)) {
            return null;
        }
        String path =
            'missions/phases/' +
            EncodingUtil.urlEncode(ctx.apiPhaseId, 'UTF-8') +
            '/messages';
        String body = postBody != null ? JSON.serialize(postBody) : null;
        HttpResponse res = sendRequest(method, path, body);
        if (res.getStatusCode() >= 200 && res.getStatusCode() < 300) {
            return res;
        }
        throw new AuraHandledException(httpError(res));
    }

    private static MessageDto buildLocalDtoFromExchange(
        SObject row,
        String content,
        String tag
    ) {
        MessageDto dto = new MessageDto();
        dto.sfExchangeId = (String) row.get('Id');
        dto.content = content;
        dto.tag = tag;
        dto.isMine = true;
        dto.deliveredToGestionnaire = false;
        return dto;
    }

    private static String extractTagFromExchange(SObject row) {
        if (row == null) {
            return null;
        }
        String tag = stringVal(row.get('Tag_message__c'));
        if (String.isNotBlank(tag)) {
            return tag;
        }
        String tagMulti = stringVal(row.get('Tag__c'));
        if (String.isNotBlank(tagMulti)) {
            return tagMulti.contains(';') ? tagMulti.split(';')[0].trim() : tagMulti;
        }
        return null;
    }

    private static String normalizeTagForApi(String raw) {
        if (String.isBlank(raw)) {
            return null;
        }
        String key = raw.trim().toUpperCase();
        if (key == 'QUESTION_TECHNIQUE' || key.contains('QUESTION')) {
            return 'QUESTION_TECHNIQUE';
        }
        if (key == 'DEMANDE_PIECES' || key.contains('PIECES') || key.contains('PIÈCES')) {
            return 'DEMANDE_PIECES';
        }
        if (key == 'INFORMATION' || key.contains('INFORM')) {
            return 'INFORMATION';
        }
        return raw.trim();
    }

    private static Boolean hasDeliveredApiEquivalent(
        List<MessageDto> apiMessages,
        MessageDto local
    ) {
        if (local == null || apiMessages == null) {
            return false;
        }
        for (MessageDto api : apiMessages) {
            if (api != null
                && api.deliveredToGestionnaire == true
                && sameMessageContent(api, local)) {
                return true;
            }
        }
        return false;
    }

    private static Integer resolveApiIdFromEquivalent(
        List<MessageDto> apiMessages,
        MessageDto local
    ) {
        if (local == null || apiMessages == null) {
            return null;
        }
        for (MessageDto api : apiMessages) {
            if (api != null
                && api.deliveredToGestionnaire == true
                && sameMessageContent(api, local)
                && api.id != null) {
                return api.id;
            }
        }
        return null;
    }

    private static Boolean sameMessageContent(MessageDto a, MessageDto b) {
        if (a == null || b == null || String.isBlank(a.content) || String.isBlank(b.content)) {
            return false;
        }
        return a.content.trim().equalsIgnoreCase(b.content.trim());
    }

    private static MessageDto parsePostMessageResponse(String body, String contentTrimmed) {
        if (String.isBlank(body)) {
            return null;
        }
        List<MessageDto> parsed = mapMessages(body);
        if (parsed.isEmpty()) {
            parsed = mapMessages('[' + body + ']');
        }
        if (parsed.isEmpty()) {
            return null;
        }
        MessageDto dto = parsed[0];
        if (String.isBlank(dto.content)) {
            dto.content = contentTrimmed;
        }
        return dto;
    }

    private static MessageDto refreshExchangeDto(Id echangeId, MessageDto fallback) {
        MessageDto refreshed = echangeId != null
            ? MissionPhaseEchangeLocalService.getById(echangeId)
            : null;
        return refreshed != null ? refreshed : fallback;
    }

    private static Id parseEchangeId(String sfExchangeId) {
        if (String.isBlank(sfExchangeId)) {
            return null;
        }
        try {
            return (Id) sfExchangeId;
        } catch (Exception e) {
            return null;
        }
    }

    private static String resolveSenderNameForReplay(SObject row, String defaultSender) {
        if (row != null) {
            try {
                Object nomField = row.get('Expediteur_Nom__c');
                if (nomField != null && String.isNotBlank(String.valueOf(nomField))) {
                    return String.valueOf(nomField);
                }
            } catch (Exception e) {
                // champ absent
            }
        }
        return String.isNotBlank(defaultSender) ? defaultSender : 'Prestataire';
    }

    private static List<MessageDto> sortMessagesBySentAt(List<MessageDto> items) {
        List<MessageDto> sorted = new List<MessageDto>();
        if (items == null || items.isEmpty()) {
            return sorted;
        }
        List<MessageSortable> wrappers = new List<MessageSortable>();
        for (MessageDto dto : items) {
            if (dto != null) {
                wrappers.add(new MessageSortable(dto));
            }
        }
        wrappers.sort();
        for (MessageSortable w : wrappers) {
            sorted.add(w.dto);
        }
        return sorted;
    }

    private class MessageSortable implements Comparable {
        MessageDto dto;
        String sortKey;

        MessageSortable(MessageDto dto) {
            this.dto = dto;
            this.sortKey = String.isNotBlank(dto.sentAt) ? dto.sentAt : '';
        }

        public Integer compareTo(Object other) {
            MessageSortable o = (MessageSortable) other;
            if (String.isBlank(sortKey) && String.isBlank(o.sortKey)) {
                return 0;
            }
            if (String.isBlank(sortKey)) {
                return -1;
            }
            if (String.isBlank(o.sortKey)) {
                return 1;
            }
            return sortKey.compareTo(o.sortKey);
        }
    }

    private static Id currentAccountId() {
        User u = [SELECT ContactId FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
        if (u.ContactId == null) {
            return null;
        }
        Contact c = [SELECT AccountId FROM Contact WHERE Id = :u.ContactId LIMIT 1];
        return c.AccountId;
    }

    private static Id parseSalesforceId(String raw) {
        if (String.isBlank(raw)) {
            return null;
        }
        String s = raw.trim();
        if (s.length() == 15 || s.length() == 18) {
            try {
                return (Id) s;
            } catch (Exception e) {
                return null;
            }
        }
        return null;
    }

    private static HttpResponse sendRequest(String method, String path, String body) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(NAMED_CREDENTIAL + '/' + path.replaceAll('^/+', ''));
        req.setMethod(method);
        req.setTimeout(120000);
        req.setHeader('Content-Type', 'application/json; charset=UTF-8');
        req.setHeader('Accept', 'application/json');
        applyAuthHeader(req);
        if (String.isNotBlank(body)) {
            req.setBody(body);
        }
        return new Http().send(req);
    }

    private static void applyAuthHeader(HttpRequest req) {
        try {
            GED_Config__mdt cfg = GED_Config__mdt.getInstance('Default');
            if (cfg != null && String.isNotBlank(cfg.Auth_Token__c)) {
                req.setHeader('Authorization', 'Bearer ' + cfg.Auth_Token__c);
            }
        } catch (Exception e) {
            // Named Credential
        }
    }

    private static String httpError(HttpResponse res) {
        String msg = res.getStatus();
        if (String.isNotBlank(res.getBody())) {
            msg += ' — ' + res.getBody().left(500);
        }
        return 'API messagerie phase (' + res.getStatusCode() + ') : ' + msg;
    }

    private static List<MessageDto> mapMessages(String jsonBody) {
        List<MessageDto> out = new List<MessageDto>();
        if (String.isBlank(jsonBody)) {
            return out;
        }
        Object root = JSON.deserializeUntyped(jsonBody);
        List<Object> items = new List<Object>();
        if (root instanceof List<Object>) {
            items = (List<Object>) root;
        } else if (root instanceof Map<String, Object>) {
            Map<String, Object> m = (Map<String, Object>) root;
            if (m.containsKey('content') || m.containsKey('id')) {
                items.add(root);
            } else {
                for (String k : new List<String>{ 'data', 'messages', 'items', 'content' }) {
                    if (m.containsKey(k) && m.get(k) instanceof List<Object>) {
                        items = (List<Object>) m.get(k);
                        break;
                    }
                }
            }
        }
        for (Object o : items) {
            if (o instanceof Map<String, Object>) {
                out.add(mapOne((Map<String, Object>) o));
            }
        }
        return out;
    }

    private static MessageDto mapOne(Map<String, Object> m) {
        MessageDto dto = new MessageDto();
        dto.id = toInteger(m.get('id'));
        dto.content = firstNonBlank(
            new List<Object>{ m.get('content'), m.get('body'), m.get('text') }
        );
        dto.senderName = firstNonBlank(
            new List<Object>{ m.get('senderName'), m.get('sender'), m.get('expediteurNom') }
        );
        dto.senderRole = firstNonBlank(
            new List<Object>{ m.get('senderRole'), m.get('role'), m.get('senderType') }
        );
        dto.sentAt = firstNonBlank(
            new List<Object>{ m.get('sentAt'), m.get('sent_at'), m.get('dateEnvoi') }
        );
        dto.tag = resolveTagFromPayload(m.get('tag'));
        dto.isRead = toBoolean(m.get('isRead'));
        if (dto.isRead == null) {
            dto.isRead = toBoolean(m.get('read'));
        }
        dto.isMine = isPrestataireMessage(dto.senderRole);
        if (dto.deliveredToGestionnaire == null) {
            dto.deliveredToGestionnaire = dto.isMine == true;
        }
        return dto;
    }

    private static Boolean isPrestataireMessage(String role) {
        if (String.isBlank(role)) {
            return false;
        }
        String r = role.toLowerCase();
        if (r.contains('gestion') || r.contains('manager') || r.contains('gs')) {
            return false;
        }
        return r.contains('prestataire') || r.contains('provider') || r.contains('avocat');
    }

    private static String firstNonBlank(List<Object> values) {
        for (Object o : values) {
            String s = stringVal(o);
            if (String.isNotBlank(s)) {
                return s;
            }
        }
        return null;
    }

    private static Integer toInteger(Object o) {
        if (o == null) {
            return null;
        }
        if (o instanceof Integer) {
            return (Integer) o;
        }
        if (o instanceof Long) {
            return ((Long) o).intValue();
        }
        if (o instanceof Decimal) {
            return ((Decimal) o).intValue();
        }
        try {
            return Integer.valueOf(String.valueOf(o));
        } catch (Exception e) {
            return null;
        }
    }

    private static Boolean toBoolean(Object o) {
        if (o == null) {
            return null;
        }
        if (o instanceof Boolean) {
            return (Boolean) o;
        }
        return Boolean.valueOf(String.valueOf(o));
    }

    private static String stringVal(Object o) {
        return o == null ? null : String.valueOf(o);
    }

    private static String exchangeContent(SObject row) {
        if (row == null) {
            return null;
        }
        try {
            return stringVal(row.get('Contenu__c'));
        } catch (Exception e) {
            return null;
        }
    }

    private static String resolveTagFromPayload(Object tagObj) {
        if (tagObj == null) {
            return null;
        }
        if (tagObj instanceof Map<String, Object>) {
            Map<String, Object> tm = (Map<String, Object>) tagObj;
            if (tm.containsKey('code') && tm.get('code') != null) {
                return stringVal(tm.get('code'));
            }
            if (tm.containsKey('label') && tm.get('label') != null) {
                return stringVal(tm.get('label'));
            }
        }
        return stringVal(tagObj);
    }
}
