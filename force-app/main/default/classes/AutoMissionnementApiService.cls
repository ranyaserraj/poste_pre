public with sharing class AutoMissionnementApiService {

    private static final String NAMED_CREDENTIAL = 'callout:MissionAPI';
    private static final String BASE_ENDPOINT    = '/missions/self-missionning';
    private static final Integer TIMEOUT_MS      = 30000;

    @future(callout=true)
    public static void sendMissionAsync(Id missionId) {
        try {
            Mission__c mission    = loadMission(missionId);
            String endpoint       = buildEndpoint(mission.Branche__c, mission.Type_Prestataire__c);
            String payload        = buildPayload(mission);
            HttpResponse response = doPost(endpoint, payload);
            handleResponse(missionId, response);
        } catch (Exception e) {
            logError(missionId, 'sendMissionAsync', e.getMessage());
        }
    }

    public static String sendMissionSync(Id missionId) {
        Mission__c mission    = loadMission(missionId);
        String endpoint       = buildEndpoint(mission.Branche__c, mission.Type_Prestataire__c);
        String payload        = buildPayload(mission);
        HttpResponse resp     = doPost(endpoint, payload);
        return handleResponse(missionId, resp);
    }

    private static String buildEndpoint(String branche, String typePrestataire) {
        String brancheUrl     = mapBrancheUrl(branche);
        String prestataireUrl = mapPrestataireUrl(typePrestataire);
        return BASE_ENDPOINT + '/' + brancheUrl + '/' + prestataireUrl;
    }

    private static String mapBrancheUrl(String branche) {
        if (String.isBlank(branche)) return 'sante';
        Map<String, String> m = new Map<String, String>{
            'Santé'            => 'sante',
            'SANTE'            => 'sante',
            'Autocorporel'     => 'autocorporel',
            'AUTO_CORPOREL'    => 'autocorporel',
            'AT'               => 'at',
            'ACCIDENT_TRAVAIL' => 'at',
            'RD'               => 'rd',
            'RISQUES_DIVERS'   => 'rd'
        };
        return m.containsKey(branche) ? m.get(branche) : branche.toLowerCase();
    }

    private static String mapPrestataireUrl(String typePrestataire) {
        if (String.isBlank(typePrestataire)) return 'avocat';
        Map<String, String> m = new Map<String, String>{
            'Avocat'   => 'avocat',
            'AVOCAT'   => 'avocat',
            'Médecin'  => 'medecin',
            'MEDECIN'  => 'medecin',
            'Opticien' => 'opticien',
            'OPTICIEN' => 'opticien',
            'Expert'   => 'expert',
            'EXPERT'   => 'expert'
        };
        return m.containsKey(typePrestataire) ? m.get(typePrestataire) : typePrestataire.toLowerCase();
    }

    private static Mission__c loadMission(Id missionId) {
        return [
            SELECT
                Id, Name, Branche__c, Nature_Mission__c, Type_de_mission__c,
                Type_de_sinistre__c, Numero_police__c, Numero_sinistre__c,
                Date_survenance__c, Date_de_nomination__c,
                Numero_de_dossier_tribunal__c, Annee_dossier__c,
                Numero_ordre_dossier__c, Numero_de_chambre__c,
                Degre_de_tribunal__c, Juridiction__c, Nature_de_dossier__c,
                ReferencePrestataire__c, Prestataire__c, Prestataire__r.Name,
                Personnes_impliquees__c, Type_Prestataire__c,
                CreatedById, CreatedBy.Name
            FROM Mission__c
            WHERE Id = :missionId
            LIMIT 1
        ];
    }

    private static String buildPayload(Mission__c mission) {
        Map<String, Object> payload = new Map<String, Object>();

        payload.put('nature', mapNatureMission(mission.Branche__c, mission.Nature_Mission__c));

        if (String.isNotBlank(mission.Numero_police__c)) {
            payload.put('policeNumber', mission.Numero_police__c);
        }
        if (mission.Date_survenance__c != null) {
            payload.put('occurrenceDate', String.valueOf(mission.Date_survenance__c));
        }
        if (mission.Date_de_nomination__c != null) {
            payload.put('nominationDate', String.valueOf(mission.Date_de_nomination__c));
        }
        if (String.isNotBlank(mission.Numero_de_dossier_tribunal__c)) {
            payload.put('numeroDossierTribunal', mission.Numero_de_dossier_tribunal__c);
        }
        if (String.isNotBlank(mission.Degre_de_tribunal__c)) {
            payload.put('tribunalPhase', mapTribunalPhase(mission.Degre_de_tribunal__c));
        }
        if (String.isNotBlank(mission.Juridiction__c)) {
            payload.put('juridiction', mission.Juridiction__c);
        }
        if (String.isNotBlank(mission.Nature_de_dossier__c)) {
            payload.put('natureDossier', mission.Nature_de_dossier__c);
        }
        if (String.isNotBlank(mission.ReferencePrestataire__c)) {
            payload.put('providerFileNumber', mission.ReferencePrestataire__c);
        }
        if (String.isNotBlank(mission.Type_de_sinistre__c)) {
            payload.put('sinistreType', mapTypeSinistre(mission.Type_de_sinistre__c));
        }

        payload.put('gestionnaireId', String.valueOf(mission.CreatedById));
     payload.put('persons', buildPersonnes(mission.Personnes_impliquees__c, mission.Id));

        return JSON.serialize(payload);
    }

    private static List<Map<String, Object>> buildPersonnes(String personnesStr, Id missionId) {
    List<Map<String, Object>> persons = new List<Map<String, Object>>();
    if (String.isBlank(personnesStr)) return persons;

    for (String line : personnesStr.split('\n')) {
        if (String.isBlank(line)) continue;
        List<String> parts = line.split('\\|');
        if (parts.size() < 4) continue;

        Map<String, Object> person = new Map<String, Object>();
        person.put('type',        mapPersonneType(parts[0].trim()));
        person.put('lastName',    parts[2].trim());
        person.put('firstName',   parts[3].trim());
        person.put('idSalesforce', String.valueOf(missionId)); // ← ajout

        if (parts.size() > 4 && String.isNotBlank(parts[4])) {
            person.put('birthDate', parts[4].trim());
        }
        if (parts.size() > 5 && String.isNotBlank(parts[5])) {
            person.put('healthState', parts[5].trim());
        }

        persons.add(person);
    }
    return persons;
}

    private static HttpResponse doPost(String endpoint, String jsonBody) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(NAMED_CREDENTIAL + endpoint);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setHeader('Accept', 'application/json');
        req.setBody(jsonBody);
        req.setTimeout(TIMEOUT_MS);
        return new Http().send(req);
    }

    // ═════════════════════════════════════════════════════════════════════════
    // TRAITEMENT DE LA RÉPONSE
    // Ordre obligatoire : tous les callouts AVANT tout DML
    // ═════════════════════════════════════════════════════════════════════════

    private static String handleResponse(Id missionId, HttpResponse response) {
        Integer statusCode = response.getStatusCode();
        String  body       = response.getBody();

        if (statusCode >= 200 && statusCode < 300) {
            ParsedIds ids = parseExternalIds(body);

            // ── 1. CALLOUT GET phases (avant tout DML) ───────────────────────
            Long apiPhaseId = null;
            if (String.isNotBlank(ids.numeroMission)) {
                apiPhaseId = fetchPhaseIdFromApi(missionId, ids.numeroMission);
            }

            // ── 2. DML mission mère ──────────────────────────────────────────
            updateMissionExternalId(missionId, ids.idPremission, ids.idNumerique, ids.numeroMission, 'SUCCESS', null);

            // ── 3. DML phase fille ───────────────────────────────────────────
            if (apiPhaseId != null) {
                updatePhaseWithApiId(missionId, apiPhaseId);
            }

            return ids.idPremission;

        } else {
            String errorMsg = 'HTTP ' + statusCode + ' : ' + body;
            logError(missionId, 'doPost', errorMsg);
            updateMissionExternalId(missionId, null, null, null, 'ERROR', errorMsg);
            throw new CalloutException(errorMsg);
        }
    }

    // ─── Classe interne pour les deux IDs ────────────────────────────────────
    private class ParsedIds {
        public String idPremission;
        public Long   idNumerique;
        public String numeroMission;

        public ParsedIds(String pre, Long num, String numMission) {
            this.idPremission  = pre;
            this.idNumerique   = num;
            this.numeroMission = numMission;
        }
    }

    private static ParsedIds parseExternalIds(String body) {
        String idPremission  = null;
        Long   idNumerique   = null;
        String numeroMission = null;

        try {
            Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(body);

            if (responseMap.containsKey('idPremission')) {
                idPremission = String.valueOf(responseMap.get('idPremission'));
            }
            if (responseMap.containsKey('numeroMission')) {
                numeroMission = String.valueOf(responseMap.get('numeroMission'));
            }
            if (responseMap.containsKey('id')) {
                Object idObj = responseMap.get('id');
                if (idObj instanceof Integer)     idNumerique = (Long) idObj;
                else if (idObj instanceof Long)   idNumerique = (Long) idObj;
                else if (idObj instanceof String) idNumerique = Long.valueOf((String) idObj);
            }

            if (idPremission == null && responseMap.containsKey('missionId')) {
                idPremission = String.valueOf(responseMap.get('missionId'));
            }
            if (idNumerique == null && idPremission != null) {
                idNumerique = extractNumericFromPremission(idPremission);
            }

        } catch (Exception e) {
            idPremission = body.abbreviate(255);
        }

        return new ParsedIds(idPremission, idNumerique, numeroMission);
    }

    private static Long extractNumericFromPremission(String idPremission) {
        if (String.isBlank(idPremission)) return null;
        String numericPart = idPremission.replaceAll('[^0-9]', '');
        if (String.isBlank(numericPart)) return null;
        try {
            return Long.valueOf(numericPart);
        } catch (Exception e) {
            return null;
        }
    }

    private static void updateMissionExternalId(
        Id missionId,
        String idPremission,
        Long idNumerique,
        String numeroMission,
        String statut,
        String erreur
    ) {
        try {
            Mission__c m = new Mission__c(Id = missionId);
            if (String.isNotBlank(idPremission))  m.Id_Externe_API__c           = idPremission;
            if (idNumerique != null)               m.Id_Externe_API_Numerique__c = idNumerique;
            if (String.isNotBlank(numeroMission))  m.Numero_mission2__c          = numeroMission;
            if (String.isNotBlank(statut))         m.Statut_API__c               = statut;
            if (String.isNotBlank(erreur))         m.Erreur_API__c               = erreur;
            update m;
        } catch (Exception e) {
            System.debug('updateMissionExternalId error : ' + e.getMessage());
        }
    }

    private static void logError(Id missionId, String context, String message) {
        System.debug(LoggingLevel.ERROR,
            '[AutoMissionnementApiService][' + context + '] missionId=' + missionId + ' | ' + message);
    }

    // ═════════════════════════════════════════════════════════════════════════
    // CALLOUT GET phases — retourne le phase ID API (Long)
    // Doit être appelé AVANT tout DML
    // ═════════════════════════════════════════════════════════════════════════

    private static Long fetchPhaseIdFromApi(Id missionId, String numeroMission) {
        try {
            HttpRequest req = new HttpRequest();
            req.setEndpoint(NAMED_CREDENTIAL + '/missions/' + numeroMission + '/phases');
            req.setMethod('GET');
            req.setHeader('Accept', 'application/json');
            req.setTimeout(TIMEOUT_MS);

            HttpResponse res = new Http().send(req);

            System.debug('=== fetchPhaseIdFromApi ===');
            System.debug('numeroMission: ' + numeroMission);
            System.debug('HTTP status: ' + res.getStatusCode());
            System.debug('HTTP body: ' + res.getBody());

            if (res.getStatusCode() < 200 || res.getStatusCode() >= 300) {
                logError(missionId, 'fetchPhaseIdFromApi', 'HTTP ' + res.getStatusCode());
                return null;
            }

            List<Object> phases = (List<Object>) JSON.deserializeUntyped(res.getBody());
            System.debug('Nombre de phases: ' + phases.size());

            for (Object obj : phases) {
                Map<String, Object> phase     = (Map<String, Object>) obj;
                Map<String, Object> phaseType = (Map<String, Object>) phase.get('phaseType');
                System.debug('phaseType: ' + phaseType);
                if (phaseType != null && 'PREMIERE_INSTANCE' == (String) phaseType.get('code')) {
                    Object idObj = phase.get('id');
                    Long apiPhaseId = null;
                    if (idObj instanceof Integer)   apiPhaseId = (Long) idObj;
                    else if (idObj instanceof Long) apiPhaseId = (Long) idObj;
                    System.debug('apiPhaseId trouvé: ' + apiPhaseId);
                    return apiPhaseId;
                }
            }

            logError(missionId, 'fetchPhaseIdFromApi', 'Phase PREMIERE_INSTANCE non trouvée');
            return null;

        } catch (Exception e) {
            logError(missionId, 'fetchPhaseIdFromApi', e.getMessage());
            return null;
        }
    }

    // ═════════════════════════════════════════════════════════════════════════
    // DML phase fille — appelé APRÈS tous les callouts
    // ═════════════════════════════════════════════════════════════════════════

    private without sharing class PhaseQuery {
        public List<Mission__c> getPhase(Id missionId) {
            return [
                SELECT Id FROM Mission__c
                WHERE ParentId__c = :missionId
                AND Degre_de_tribunal__c = '1ère instance'
                LIMIT 1
            ];
        }
    }

    private static void updatePhaseWithApiId(Id missionId, Long apiPhaseId) {
        try {
            List<Mission__c> phases_sf = new PhaseQuery().getPhase(missionId);

            if (phases_sf.isEmpty()) {
                logError(missionId, 'updatePhaseWithApiId', 'Phase SF introuvable');
                return;
            }

            Mission__c p = new Mission__c(Id = phases_sf[0].Id);
            p.Phase_Id__c       = apiPhaseId;
            p.Id_Externe_API__c = String.valueOf(apiPhaseId);
            update p;

            System.debug('Phase SF mise à jour avec Phase_Id__c: ' + apiPhaseId);

        } catch (Exception e) {
            logError(missionId, 'updatePhaseWithApiId', e.getMessage());
        }
    }

    // ═════════════════════════════════════════════════════════════════════════
    // MAPPERS
    // ═════════════════════════════════════════════════════════════════════════

    private static String mapNatureMission(String branche, String natureSF) {
        String brancheApi = mapBrancheUrl(branche);
        String key        = brancheApi + '|' + natureSF;
        Map<String, String> m = new Map<String, String>{
            'rd|PJR'  => 'PROCEDURE_JUDICIAIRE',
            'rd|DC'   => 'DEFENSE_COMPAGNIE',
            'rd|CDRA' => 'CDRA',
            'rd|PSL'  => 'PROCEDURE_SOCIALE',
            'rd|DPV'  => 'PROCEDURE_JUDICIAIRE'
        };
        return m.containsKey(key) ? m.get(key) : null;
    }

    private static String mapTribunalPhase(String degreSF) {
        if (String.isBlank(degreSF)) return 'PREMIERE_INSTANCE';
        Map<String, String> m = new Map<String, String>{
            '1ère instance'     => 'PREMIERE_INSTANCE',
            'Appel'             => 'APPEL',
            'Cassation'         => 'CASSATION',
            'PREMIERE_INSTANCE' => 'PREMIERE_INSTANCE',
            'APPEL'             => 'APPEL',
            'CASSATION'         => 'CASSATION'
        };
        return m.containsKey(degreSF) ? m.get(degreSF) : 'PREMIERE_INSTANCE';
    }

    private static String mapTypeSinistre(String typeSF) {
        if (String.isBlank(typeSF)) return null;
        Map<String, String> m = new Map<String, String>{
            'AT'      => 'AT',
            'Maladie' => 'MP',
            'MP'      => 'MP',
            'MALADIE' => 'MP'
        };
        return m.containsKey(typeSF) ? m.get(typeSF) : typeSF;
    }

    private static String mapPersonneType(String typeSF) {
        if (String.isBlank(typeSF)) return 'VICTIM';
        Map<String, String> m = new Map<String, String>{
            'Victime'       => 'VICTIM',
            'VICTIM'        => 'VICTIM',
            'Assuré'        => 'VICTIM',
            'Tiers'         => 'THIRD_PARTY',
            'THIRD_PARTY'   => 'THIRD_PARTY',
            'Partie civile' => 'THIRD_PARTY',
            'Témoin'        => 'WITNESS',
            'WITNESS'       => 'WITNESS'
        };
        return m.containsKey(typeSF) ? m.get(typeSF) : 'VICTIM';
    }
}