/**
 * Assurés / personnes impliquées côté gestionnaire (modèle B).
 * Salesforce stocke uniquement idSalesforce ; le détail est chez le gestionnaire.
 */
public with sharing class MissionGestionnaireAssuredService {
    public static final String NAMED_CREDENTIAL = MissionGestionnaireSyncService.NAMED_CREDENTIAL;
    private static final String PENDING_JSON_VERSION = '2';
    private static final String ASSURES_SF_PATH = 'assures/salesforce/';

    public class AssuredRegistrationResult {
        public List<Object> personRefsForMissionPost = new List<Object>();
        public String persistedFieldValue;
        public String errorMessage;
    }

    /**
     * Prépare le tableau persons pour le POST mission AT.
     * Pas d'appel POST /assures (non supporté côté gestionnaire) : les assurés sont créés via le POST mission.
     */
    public static AssuredRegistrationResult preparePersonsForAtMission(Mission__c m) {
        AssuredRegistrationResult out = new AssuredRegistrationResult();
        if (m == null || String.isBlank(m.Personnes_impliquees__c)) {
            return out;
        }

        String raw = m.Personnes_impliquees__c.trim();
        String missionIdStr = String.valueOf(m.Id);

        if (isStoredSalesforceId(raw)) {
            out.personRefsForMissionPost = buildMissionPersonRefs(raw);
            out.persistedFieldValue = raw;
            return out;
        }

        List<Map<String, Object>> fullPersons;
        if (isPendingAssuresJson(raw)) {
            fullPersons = parsePendingAssuresJson(raw, missionIdStr);
        } else if (isLegacyPipeFormat(raw)) {
            fullPersons = parseLegacyPipeFormat(raw, missionIdStr);
        } else {
            out.errorMessage = 'Format Personnes_impliquees__c non reconnu.';
            return out;
        }

        if (fullPersons.isEmpty()) {
            return out;
        }

        List<Object> payload = new List<Object>();
        for (Map<String, Object> person : fullPersons) {
            payload.add(person);
        }
        out.personRefsForMissionPost = payload;
        out.persistedFieldValue = missionIdStr;
        return out;
    }

    @AuraEnabled(cacheable=false)
    public static List<Map<String, Object>> getAssuresBySalesforceId(String idSalesforce) {
        if (String.isBlank(idSalesforce)) {
            throw new AuraHandledException('idSalesforce obligatoire.');
        }
        HttpResponse res = sendRequest(
            'GET',
            ASSURES_SF_PATH + EncodingUtil.urlEncode(idSalesforce.trim(), 'UTF-8'),
            null
        );
        if (res.getStatusCode() < 200 || res.getStatusCode() >= 300) {
            throw new AuraHandledException(httpError('Assurés Salesforce', res));
        }
        return mapAssuredList(res.getBody());
    }

    private static List<Object> buildMissionPersonRefs(String idSalesforce) {
        return new List<Object>{ new Map<String, Object>{ 'idSalesforce' => idSalesforce } };
    }

    private static Boolean isStoredSalesforceId(String raw) {
        if (String.isBlank(raw)) {
            return false;
        }
        String s = raw.trim();
        return (s.length() == 15 || s.length() == 18) && Pattern.matches('^[a-zA-Z0-9]{15,18}$', s);
    }

    private static Boolean isPendingAssuresJson(String raw) {
        return String.isNotBlank(raw) && raw.trim().startsWith('{');
    }

    private static Boolean isLegacyPipeFormat(String raw) {
        return String.isNotBlank(raw) && raw.contains('|');
    }

    private static Boolean isPendingVersion(Object v) {
        if (v == null) {
            return false;
        }
        return PENDING_JSON_VERSION.equals(stringVal(v));
    }

    private static List<Map<String, Object>> parsePendingAssuresJson(String raw, String idSalesforce) {
        List<Map<String, Object>> out = new List<Map<String, Object>>();
        try {
            Map<String, Object> root = (Map<String, Object>) JSON.deserializeUntyped(raw);
            if (root == null || !isPendingVersion(root.get('v'))) {
                return out;
            }
            Object assuresObj = root.get('assures');
            if (!(assuresObj instanceof List<Object>)) {
                return out;
            }
            for (Object o : (List<Object>) assuresObj) {
                if (o instanceof Map<String, Object>) {
                    Map<String, Object> row = mapPortailPersonToApi((Map<String, Object>) o, idSalesforce);
                    if (row != null) {
                        out.add(row);
                    }
                }
            }
        } catch (Exception e) {
            // ignore
        }
        return out;
    }

    private static List<Map<String, Object>> parseLegacyPipeFormat(String raw, String idSalesforce) {
        List<Map<String, Object>> out = new List<Map<String, Object>>();
        for (String line : raw.split('\n')) {
            if (String.isBlank(line)) {
                continue;
            }
            List<String> p = line.split('\\|', -1);
            if (p.size() < 4) {
                continue;
            }
            Map<String, Object> portail = new Map<String, Object>{
                'personType' => p[0],
                'civilite' => p.size() > 1 ? p[1] : null,
                'nom' => p.size() > 2 ? p[2] : '',
                'prenom' => p.size() > 3 ? p[3] : '',
                'dateNaissance' => p.size() > 4 ? p[4] : null,
                'etatSante' => p.size() > 5 ? p[5] : null,
                'cin' => p.size() > 6 ? p[6] : null
            };
            Map<String, Object> row = mapPortailPersonToApi(portail, idSalesforce);
            if (row != null) {
                out.add(row);
            }
        }
        return out;
    }

    private static Map<String, Object> mapPortailPersonToApi(Map<String, Object> portail, String idSalesforce) {
        if (portail == null) {
            return null;
        }
        String lastName = stringVal(portail.get('nom'));
        String firstName = stringVal(portail.get('prenom'));
        if (String.isBlank(lastName) && String.isBlank(firstName)) {
            return null;
        }
        Map<String, Object> api = new Map<String, Object>{
            'civility' => stringVal(portail.get('civilite')),
            'lastName' => lastName != null ? lastName : '',
            'firstName' => firstName != null ? firstName : '',
            'birthDate' => stringVal(portail.get('dateNaissance')),
            'type' => mapPersonType(stringVal(portail.get('personType'))),
            'idSalesforce' => idSalesforce
        };
        String health = stringVal(portail.get('etatSante'));
        if (String.isNotBlank(health)) {
            api.put('healthState', health);
        }
        String cin = stringVal(portail.get('cin'));
        if (String.isNotBlank(cin)) {
            api.put('cin', cin);
        }
        return api;
    }

    private static String mapPersonType(String typeFr) {
        if (String.isBlank(typeFr)) {
            return 'VICTIM';
        }
        if (typeFr.equalsIgnoreCase('Victime')) {
            return 'VICTIM';
        }
        if (typeFr.equalsIgnoreCase('Assuré') || typeFr.equalsIgnoreCase('Assure')) {
            return 'VICTIM';
        }
        if (typeFr.equalsIgnoreCase('Tiers')) {
            return 'THIRD_PARTY';
        }
        if (typeFr.equalsIgnoreCase('Témoin') || typeFr.equalsIgnoreCase('Temoin')) {
            return 'WITNESS';
        }
        return 'VICTIM';
    }

    private static List<Map<String, Object>> mapAssuredList(String jsonBody) {
        List<Map<String, Object>> out = new List<Map<String, Object>>();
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
                out.add((Map<String, Object>) o);
            }
        }
        return out;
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

    private static String stringVal(Object o) {
        return o == null ? null : String.valueOf(o);
    }
}
