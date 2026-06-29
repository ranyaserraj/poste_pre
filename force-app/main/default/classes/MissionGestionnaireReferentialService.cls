/**
 * Référentiel gestionnaire : polices et sinistres (validation avant self-missionning).
 */
public with sharing class MissionGestionnaireReferentialService {

    public static final String NAMED_CREDENTIAL = MissionGestionnaireSyncService.NAMED_CREDENTIAL;

    public class PoliceSearchDto {
        @AuraEnabled public String numeroPolice;
        @AuraEnabled public String raisonSociale;
        @AuraEnabled public String codeIntermediaire;
        @AuraEnabled public String nomIntermediaire;
        @AuraEnabled public Boolean isValid;
        @AuraEnabled public Long policeId;
    }

    public class PoliceValidationDto {
        @AuraEnabled public Boolean valid;
        @AuraEnabled public String message;
        @AuraEnabled public Long policeId;
        @AuraEnabled public String numeroPolice;
    }

    @AuraEnabled(cacheable=false)
    public static List<PoliceSearchDto> searchPolices(String numeroPolice, String raisonSociale) {
        Map<String, Object> body = new Map<String, Object>();
        if (String.isNotBlank(numeroPolice)) {
            body.put('numeroPolice', numeroPolice.trim());
        }
        if (String.isNotBlank(raisonSociale)) {
            body.put('raisonSociale', raisonSociale.trim());
        }
        HttpResponse res = sendRequest('POST', 'polices/search', JSON.serialize(body));
        if (res.getStatusCode() < 200 || res.getStatusCode() >= 300) {
            throw new AuraHandledException(httpError('Recherche police', res));
        }
        return mapPoliceSearchList(res.getBody());
    }

    @AuraEnabled(cacheable=false)
    public static PoliceValidationDto validatePolice(String policeNumber, String occurrenceDateIso) {
        if (String.isBlank(policeNumber)) {
            throw new AuraHandledException('Numéro de police obligatoire.');
        }
        Map<String, Object> body = new Map<String, Object>{
            'policeNumber' => policeNumber.trim(),
            'occurrenceDate' => String.isNotBlank(occurrenceDateIso)
                ? occurrenceDateIso.trim()
                : formatDateIso(Date.today())
        };
        HttpResponse res = sendRequest('POST', 'polices/validate', JSON.serialize(body));
        if (res.getStatusCode() < 200 || res.getStatusCode() >= 300) {
            throw new AuraHandledException(httpError('Validation police', res));
        }
        return mapPoliceValidation(res.getBody());
    }

    /**
     * Contrôles avant POST self-missionning. Retourne null si OK, sinon message d'erreur.
     */
    public static String validateBeforeSync(Mission__c m, Gestionnaire_Sync__mdt cfg) {
        if (m == null) {
            return 'Mission introuvable.';
        }
        if (!MissionGestionnaireSyncService.envoyerNumeroPoliceApi()) {
            return null;
        }
        String policeNum = resolvePoliceForMission(m, cfg);
        if (String.isBlank(policeNum)) {
            return null;
        }
        Date occ = m.Date_survenance__c != null ? m.Date_survenance__c : Date.today();
        try {
            PoliceValidationDto pv = validatePolice(
                policeNum,
                formatDateIso(occ)
            );
            if (pv == null || pv.valid != true) {
                return String.isNotBlank(pv?.message)
                    ? pv.message
                    : 'Police invalide pour la date de survenance.';
            }
            if (isBrancheAt(m.Branche__c) && String.isNotBlank(m.Numero_sinistre__c)) {
                String sinErr = validateSinistreExists(
                    m.Numero_sinistre__c.trim(),
                    pv.policeId,
                    policeNum
                );
                if (String.isNotBlank(sinErr)) {
                    return sinErr;
                }
            }
        } catch (AuraHandledException e) {
            return e.getMessage();
        } catch (Exception e) {
            return truncate(e.getMessage(), 32768);
        }
        return null;
    }

    private static String validateSinistreExists(
        String numeroSinistre,
        Long policeId,
        String policeNumber
    ) {
        Long pid = policeId;
        if (pid == null) {
            try {
                PoliceValidationDto pv = validatePolice(policeNumber, formatDateIso(Date.today()));
                pid = pv != null ? pv.policeId : null;
            } catch (Exception e) {
                return 'Impossible de valider la police avant contrôle sinistre.';
            }
        }
        if (pid == null) {
            return 'Sinistre introuvable : identifiant police manquant après validation.';
        }
        HttpResponse res = sendRequest(
            'GET',
            'sinistres/police/' + EncodingUtil.urlEncode(String.valueOf(pid), 'UTF-8'),
            null
        );
        if (res.getStatusCode() == 404) {
            return 'Sinistre non trouvé : ' + numeroSinistre;
        }
        if (res.getStatusCode() < 200 || res.getStatusCode() >= 300) {
            return httpError('Sinistres police', res);
        }
        if (sinistreInPayload(res.getBody(), numeroSinistre)) {
            return null;
        }
        return 'Sinistre non trouvé : ' + numeroSinistre;
    }

    private static Boolean sinistreInPayload(String jsonBody, String numeroSinistre) {
        if (String.isBlank(jsonBody) || String.isBlank(numeroSinistre)) {
            return false;
        }
        String target = numeroSinistre.trim();
        try {
            Object root = JSON.deserializeUntyped(jsonBody);
            List<Object> items = new List<Object>();
            if (root instanceof List<Object>) {
                items = (List<Object>) root;
            } else if (root instanceof Map<String, Object>) {
                items.add(root);
            }
            for (Object o : items) {
                if (o instanceof Map<String, Object>) {
                    Map<String, Object> row = (Map<String, Object>) o;
                    if (row.containsKey('numeroSinistre') && row.get('numeroSinistre') != null) {
                        if (target.equalsIgnoreCase(String.valueOf(row.get('numeroSinistre')).trim())) {
                            return true;
                        }
                    }
                }
            }
        } catch (Exception e) {
            // ignore
        }
        return jsonBody.toLowerCase().contains('"' + target.toLowerCase() + '"');
    }

    private static List<PoliceSearchDto> mapPoliceSearchList(String jsonBody) {
        List<PoliceSearchDto> out = new List<PoliceSearchDto>();
        if (String.isBlank(jsonBody)) {
            return out;
        }
        Object root = JSON.deserializeUntyped(jsonBody);
        List<Object> items = new List<Object>();
        if (root instanceof List<Object>) {
            items = (List<Object>) root;
        } else if (root instanceof Map<String, Object>) {
            items.add(root);
        }
        for (Object o : items) {
            if (o instanceof Map<String, Object>) {
                out.add(mapPoliceSearch((Map<String, Object>) o));
            }
        }
        return out;
    }

    private static PoliceSearchDto mapPoliceSearch(Map<String, Object> m) {
        PoliceSearchDto dto = new PoliceSearchDto();
        dto.numeroPolice = stringVal(m.get('numeroPolice'));
        dto.raisonSociale = stringVal(m.get('raisonSociale'));
        dto.codeIntermediaire = stringVal(m.get('codeIntermediaire'));
        dto.nomIntermediaire = stringVal(m.get('nomIntermediaire'));
        dto.isValid = toBoolean(m.get('isValid'));
        dto.policeId = toLong(m.get('id'));
        if (dto.policeId == null) {
            dto.policeId = toLong(m.get('policeId'));
        }
        return dto;
    }

    private static PoliceValidationDto mapPoliceValidation(String jsonBody) {
        PoliceValidationDto dto = new PoliceValidationDto();
        if (String.isBlank(jsonBody)) {
            dto.valid = false;
            dto.message = 'Réponse vide';
            return dto;
        }
        Map<String, Object> m = (Map<String, Object>) JSON.deserializeUntyped(jsonBody);
        dto.valid = toBoolean(m.get('valid'));
        dto.message = stringVal(m.get('message'));
        dto.policeId = toLong(m.get('policeId'));
        dto.numeroPolice = stringVal(m.get('numeroPolice'));
        return dto;
    }

    private static String resolvePoliceForMission(Mission__c m, Gestionnaire_Sync__mdt cfg) {
        if (!MissionGestionnaireSyncService.envoyerNumeroPoliceApi()) {
            return null;
        }
        if (cfg != null && forcerPoliceDefaut(cfg)) {
            return defaultPoliceForBranch(cfg, m.Branche__c);
        }
        if (String.isNotBlank(m.Numero_police__c)) {
            return m.Numero_police__c.trim();
        }
        return null;
    }

    public static String defaultPoliceForBranch(Gestionnaire_Sync__mdt cfg, String branche) {
        if (cfg == null) {
            return null;
        }
        if (isBrancheSante(branche)) {
            String s = cfg.Default_Numero_Police_Sante__c;
            if (String.isNotBlank(s)) {
                return s.trim();
            }
        }
        if (isBrancheAt(branche)) {
            String a = cfg.Default_Numero_Police_AT__c;
            if (String.isNotBlank(a)) {
                return a.trim();
            }
        }
        return String.isNotBlank(cfg.Default_Numero_Police__c)
            ? cfg.Default_Numero_Police__c.trim()
            : null;
    }

    private static Boolean forcerPoliceDefaut(Gestionnaire_Sync__mdt cfg) {
        try {
            Object v = cfg.get('Forcer_Numero_Police_Defaut__c');
            return v instanceof Boolean && (Boolean) v;
        } catch (Exception e) {
            return false;
        }
    }

    private static Boolean isBrancheAt(String branche) {
        return String.isNotBlank(branche) && branche.equalsIgnoreCase('AT');
    }

    private static Boolean isBrancheSante(String branche) {
        if (String.isBlank(branche)) {
            return false;
        }
        return branche.equalsIgnoreCase('Santé') || branche.equalsIgnoreCase('Sante');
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
            GED_Config__mdt ged = GED_Config__mdt.getInstance('Default');
            if (ged != null && String.isNotBlank(ged.Auth_Token__c)) {
                req.setHeader('Authorization', 'Bearer ' + ged.Auth_Token__c);
            }
        } catch (Exception e) {
            // Named Credential
        }
    }

    private static String httpError(String label, HttpResponse res) {
        String msg = label + ' (' + res.getStatusCode() + ') : ' + res.getStatus();
        if (String.isNotBlank(res.getBody())) {
            msg += ' — ' + res.getBody().left(500);
        }
        return msg;
    }

    private static String formatDateIso(Date d) {
        Datetime dt = Datetime.newInstanceGmt(d.year(), d.month(), d.day());
        return dt.formatGmt('yyyy-MM-dd');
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

    private static Long toLong(Object o) {
        if (o == null) {
            return null;
        }
        if (o instanceof Long) {
            return (Long) o;
        }
        if (o instanceof Integer) {
            return (Long) o;
        }
        if (o instanceof Decimal) {
            return ((Decimal) o).longValue();
        }
        try {
            return Long.valueOf(String.valueOf(o));
        } catch (Exception e) {
            return null;
        }
    }

    private static String truncate(String s, Integer maxLen) {
        if (s == null) {
            return null;
        }
        return s.length() > maxLen ? s.substring(0, maxLen) : s;
    }
}
