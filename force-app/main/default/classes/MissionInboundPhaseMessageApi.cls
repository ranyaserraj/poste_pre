/**
 * API REST entrante — mock poste gestionnaire pour messagerie phase.
 * POST /services/apexrest/portail/v1/missions/phases/{phaseId}/messages
 */
@RestResource(urlMapping='/portail/v1/missions/phases/*/messages')
global without sharing class MissionInboundPhaseMessageApi {

    @HttpPost
    global static void createMessage() {
        RestRequest req = RestContext.request;
        RestResponse res = RestContext.response;

        String phaseId = extractPhaseId(req);
        if (String.isBlank(phaseId)) {
            writeJson(res, 400, errorBody('phaseId manquant dans l\'URL.'));
            return;
        }

        MissionInboundPhaseMessageService.InboundRequest inbound;
        try {
            inbound = parseBody(req.requestBody == null ? null : req.requestBody.toString());
        } catch (Exception e) {
            writeJson(res, 400, errorBody('JSON invalide : ' + e.getMessage()));
            return;
        }

        MissionInboundPhaseMessageService.InboundResult result =
            MissionInboundPhaseMessageService.forwardToGestionnaireApi(phaseId, inbound);

        if (result.httpStatus == 201) {
            Map<String, Object> ok = new Map<String, Object>{
                'status' => 'ok',
                'phaseId' => result.phaseId,
                'deliveredToGestionnaire' => true
            };
            if (result.messageId != null) {
                ok.put('messageId', result.messageId);
            }
            writeJson(res, 201, ok);
            return;
        }

        writeJson(res, result.httpStatus, errorBody(result.error));
    }

    private static MissionInboundPhaseMessageService.InboundRequest parseBody(String raw) {
        MissionInboundPhaseMessageService.InboundRequest inbound =
            new MissionInboundPhaseMessageService.InboundRequest();
        if (String.isBlank(raw)) {
            return inbound;
        }
        Object root = JSON.deserializeUntyped(raw);
        if (!(root instanceof Map<String, Object>)) {
            throw new IllegalArgumentException('Objet JSON attendu.');
        }
        Map<String, Object> m = (Map<String, Object>) root;
        inbound.content = stringVal(m.get('content'));
        inbound.tag = tagFromPayload(m.get('tag'));
        inbound.senderName = stringVal(m.get('senderName'));
        inbound.senderRole = stringVal(m.get('senderRole'));
        inbound.sentAt = stringVal(m.get('sentAt'));
        inbound.isRead = toBoolean(m.get('isRead'));
        if (inbound.isRead == null) {
            inbound.isRead = toBoolean(m.get('read'));
        }
        return inbound;
    }

    private static String tagFromPayload(Object tagObj) {
        if (tagObj == null) {
            return null;
        }
        if (tagObj instanceof Map<String, Object>) {
            Map<String, Object> tm = (Map<String, Object>) tagObj;
            if (tm.containsKey('code') && tm.get('code') != null) {
                return String.valueOf(tm.get('code')).trim();
            }
        }
        return String.valueOf(tagObj).trim();
    }

    private static String extractPhaseId(RestRequest req) {
        if (req == null) {
            return null;
        }
        if (req.params != null && req.params.containsKey('phaseId')) {
            return req.params.get('phaseId');
        }
        String uri = req.requestURI;
        if (String.isBlank(uri)) {
            return null;
        }
        List<String> parts = uri.split('/');
        for (Integer i = 0; i < parts.size(); i++) {
            if ('phases'.equalsIgnoreCase(parts[i]) && i + 1 < parts.size()) {
                String candidate = parts[i + 1];
                if (String.isNotBlank(candidate) && !'messages'.equalsIgnoreCase(candidate)) {
                    return candidate;
                }
            }
        }
        return null;
    }

    private static Map<String, Object> errorBody(String message) {
        return new Map<String, Object>{
            'status' => 'error',
            'message' => message
        };
    }

    private static void writeJson(
        RestResponse res,
        Integer statusCode,
        Map<String, Object> body
    ) {
        res.statusCode = statusCode;
        res.addHeader('Content-Type', 'application/json; charset=UTF-8');
        res.responseBody = Blob.valueOf(JSON.serialize(body));
    }

    private static String stringVal(Object o) {
        return o == null ? null : String.valueOf(o);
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
}
