/**
 * Relais POST gestionnaire → API /missions/phases/{phaseId}/messages (mock inbound phase).
 */
public without sharing class MissionInboundPhaseMessageService {

    private static final String NAMED_CREDENTIAL = 'callout:Gestionnaire_Auto_Missionnement';

    public class InboundRequest {
        public String content;
        public String tag;
        public String senderName;
        public String senderRole;
        public String sentAt;
        public Boolean isRead;
    }

    public class InboundResult {
        public Integer httpStatus;
        public String status;
        public String phaseId;
        public Integer messageId;
        public Boolean deliveredToGestionnaire;
        public String error;
        public MissionPhaseMessageController.MessageDto message;
    }

    public static InboundResult forwardToGestionnaireApi(
        String phaseId,
        InboundRequest input
    ) {
        InboundResult out = new InboundResult();
        out.phaseId = normalizePhaseId(phaseId);
        out.httpStatus = 400;
        out.status = 'error';
        out.deliveredToGestionnaire = false;

        if (input == null) {
            out.error = 'Corps JSON requis.';
            return out;
        }

        String content = String.isBlank(input.content) ? null : input.content.trim();
        String tag = normalizeTag(input.tag);
        if (String.isBlank(content)) {
            out.error = 'content obligatoire.';
            return out;
        }
        if (String.isBlank(tag)) {
            out.error = 'tag obligatoire (QUESTION_TECHNIQUE, DEMANDE_PIECES, INFORMATION).';
            return out;
        }
        if (String.isBlank(out.phaseId)) {
            out.error = 'phaseId invalide.';
            return out;
        }

        Mission__c phaseRow = findPhaseMissionByApiId(out.phaseId);
        if (phaseRow == null) {
            out.httpStatus = 404;
            out.error = 'Aucune mission-phase Salesforce pour phaseId ' + out.phaseId + '.';
            return out;
        }
        if (!MissionPhaseMessagingUtil.isPhaseMissionRecord(phaseRow)) {
            out.httpStatus = 422;
            out.error = 'Enregistrement trouvé sans ParentId__c (pas une phase).';
            return out;
        }

        String senderName = String.isBlank(input.senderName)
            ? 'Gestionnaire'
            : input.senderName.trim();
        String senderRole = String.isBlank(input.senderRole)
            ? 'GESTIONNAIRE'
            : input.senderRole.trim();

        Map<String, Object> body = buildPostBody(
            out.phaseId,
            content,
            tag,
            senderName,
            senderRole,
            input.sentAt,
            input.isRead
        );

        HttpResponse res;
        try {
            res = sendPost(out.phaseId, body);
        } catch (Exception e) {
            out.httpStatus = 502;
            out.error = e.getMessage();
            return out;
        }

        if (res == null) {
            out.httpStatus = 502;
            out.error = 'API gestionnaire : aucune réponse.';
            return out;
        }

        if (res.getStatusCode() < 200 || res.getStatusCode() >= 300) {
            out.httpStatus = 502;
            out.error = httpError(res);
            return out;
        }

        MissionPhaseMessageController.MessageDto dto = parsePostResponse(res.getBody(), content);
        out.httpStatus = 201;
        out.status = 'ok';
        out.deliveredToGestionnaire = true;
        out.message = dto;
        if (dto != null && dto.id != null) {
            out.messageId = dto.id;
        }

        if (MissionPhaseEchangeLocalService.isAvailable()) {
            try {
                MissionPhaseMessageController.MessageDto stored =
                    MissionPhaseEchangeLocalService.createInboundSynced(
                        phaseRow.Id,
                        content,
                        tag,
                        senderName,
                        out.messageId,
                        input.sentAt
                    );
                if (stored != null) {
                    out.message = stored;
                }
            } catch (Exception storeEx) {
                out.error =
                    (String.isNotBlank(out.error) ? out.error + ' | ' : '') +
                    'Echange__c : ' +
                    storeEx.getMessage();
            }
        }

        return out;
    }

    private static String normalizePhaseId(String raw) {
        return String.isBlank(raw) ? null : raw.trim();
    }

    private static String normalizeTag(Object tagObj) {
        if (tagObj == null) {
            return null;
        }
        if (tagObj instanceof Map<String, Object>) {
            Map<String, Object> tm = (Map<String, Object>) tagObj;
            if (tm.containsKey('code') && tm.get('code') != null) {
                return String.valueOf(tm.get('code')).trim();
            }
        }
        String s = String.valueOf(tagObj).trim();
        return String.isBlank(s) ? null : s;
    }

    private static Mission__c findPhaseMissionByApiId(String phaseApiId) {
        if (!MissionPhaseMessagingUtil.phaseFieldAvailable()) {
            return null;
        }
        Decimal phaseNum;
        try {
            phaseNum = Decimal.valueOf(phaseApiId);
        } catch (Exception e) {
            return null;
        }
        List<Mission__c> rows = [
            SELECT Id, ParentId__c, Type_Prestataire__c, Phase_Id__c
            FROM Mission__c
            WHERE Phase_Id__c = :phaseNum
            AND ParentId__c != NULL
            LIMIT 1
        ];
        return rows.isEmpty() ? null : rows[0];
    }

    private static Map<String, Object> buildPostBody(
        String phaseApiId,
        String content,
        String tag,
        String senderName,
        String senderRole,
        String sentAt,
        Boolean isRead
    ) {
        Integer phaseIdNum = 0;
        try {
            phaseIdNum = Integer.valueOf(phaseApiId);
        } catch (Exception e) {
            try {
                phaseIdNum = Decimal.valueOf(phaseApiId).intValue();
            } catch (Exception e2) {
                phaseIdNum = 0;
            }
        }
        Boolean readFlag = isRead == true;
        String sent = String.isNotBlank(sentAt)
            ? sentAt.trim()
            : Datetime.now().formatGmt('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'');
        return new Map<String, Object>{
            'id' => 0,
            'phaseId' => phaseIdNum,
            'missionId' => 0,
            'content' => content,
            'tag' => tag,
            'sentAt' => sent,
            'isRead' => readFlag,
            'read' => readFlag,
            'senderName' => senderName,
            'senderRole' => senderRole,
            'attachments' => new List<Object>(),
            'attachmentIds' => new List<Object>()
        };
    }

    private static HttpResponse sendPost(String phaseApiId, Map<String, Object> body) {
        String path =
            'missions/phases/' +
            EncodingUtil.urlEncode(phaseApiId, 'UTF-8') +
            '/messages';
        HttpRequest req = new HttpRequest();
        req.setEndpoint(NAMED_CREDENTIAL + '/' + path);
        req.setMethod('POST');
        req.setTimeout(120000);
        req.setHeader('Content-Type', 'application/json; charset=UTF-8');
        req.setHeader('Accept', 'application/json');
        applyOutboundAuth(req);
        req.setBody(JSON.serialize(body));
        return new Http().send(req);
    }

    private static void applyOutboundAuth(HttpRequest req) {
        try {
            GED_Config__mdt cfg = GED_Config__mdt.getInstance('Default');
            if (cfg != null && String.isNotBlank(cfg.Auth_Token__c)) {
                req.setHeader('Authorization', 'Bearer ' + cfg.Auth_Token__c);
            }
        } catch (Exception e) {
            // Named Credential
        }
    }

    private static MissionPhaseMessageController.MessageDto parsePostResponse(
        String body,
        String contentTrimmed
    ) {
        if (String.isBlank(body)) {
            return null;
        }
        Object root = JSON.deserializeUntyped(body);
        if (root instanceof Map<String, Object>) {
            Map<String, Object> m = (Map<String, Object>) root;
            MissionPhaseMessageController.MessageDto dto = new MissionPhaseMessageController.MessageDto();
            if (m.containsKey('id')) {
                dto.id = Integer.valueOf(String.valueOf(m.get('id')));
            }
            dto.content = contentTrimmed;
            dto.deliveredToGestionnaire = true;
            dto.isMine = false;
            return dto;
        }
        return null;
    }

    private static String httpError(HttpResponse res) {
        String msg = res.getStatus();
        if (String.isNotBlank(res.getBody())) {
            msg += ' — ' + res.getBody().left(500);
        }
        return 'API (' + res.getStatusCode() + ') : ' + msg;
    }
}
