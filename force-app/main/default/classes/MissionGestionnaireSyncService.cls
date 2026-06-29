/**
 * Synchronisation asynchrone des missions auto-missionnement médecin vers l'API « Poste gestionnaire ».
 * Routage et codes « nature » configurés dans Gestionnaire_API_Mapping__mdt ; id gestionnaire dans Gestionnaire_Sync__mdt.Default.
 * Corps JSON aligné sur POST /missions/self-missionning/{branche}/{role} (ex. at/medecin, sante/medecin).
 */
public without sharing class MissionGestionnaireSyncService {
    public static final String NAMED_CREDENTIAL = 'callout:Gestionnaire_Auto_Missionnement';
    /** Un seul chemin côté API : /api/v1/missions/self-missionning */
    private static final String SELF_MISSIONNING_PATH = 'missions/self-missionning';
    /**
     * Active la validation référentiel police/sinistre et l'injection police/sinistre par défaut (CMDT).
     * Le numéro saisi sur la mission (Numero_police__c) est toujours envoyé lorsqu'il est renseigné.
     */
    @TestVisible
    private static final Boolean ENVOYER_NUMERO_POLICE_API = false;

    private static List<Gestionnaire_API_Mapping__mdt> mappingCache;

    /** Indique si policeNumber doit être envoyé / validé (flag temporaire). */
    public static Boolean envoyerNumeroPoliceApi() {
        return ENVOYER_NUMERO_POLICE_API;
    }

    public static Boolean shouldEnqueue(Mission__c m) {
        if (m == null) {
            return false;
        }
        if (m.Type_de_mission__c != 'Auto-missionnement') {
            return false;
        }
        Gestionnaire_Sync__mdt cfg = Gestionnaire_Sync__mdt.getInstance('Default');
        if (cfg == null || !cfg.Actif__c) {
            return false;
        }
        return resolveMapping(m) != null;
    }

    public static void syncMission(Id missionId) {
        Gestionnaire_Sync__mdt cfg = Gestionnaire_Sync__mdt.getInstance('Default');
        if (cfg == null || !cfg.Actif__c) {
            return;
        }
        String gestionnaireId = cfg.Gestionnaire_Id__c;
        if (String.isBlank(gestionnaireId)) {
            updateApiStatus(missionId, null, 'Skipped', 'Gestionnaire_Id__c vide (CMDT Default).');
            return;
        }

        Mission__c m;
        try {
            m = [
                SELECT
                    Id,
                    Branche__c,
                    Nature_Mission__c,
                    Type_Prestataire__c,
                    Type_de_mission__c,
                    Heure_debut_passage__c,
                    Heure_fin_passage__c,
                    Nombre_dossiers__c,
                    Type_Sinistre__c,
                    Numero_police__c,
                    Date_survenance__c,
                    Date_nomination__c,
                    Date_convocation__c,
                    Reference_dossier_prestataire__c,
                    Numero_sinistre__c,
                    Nom_societe__c,
                    Personnes_impliquees__c
                FROM Mission__c
                WHERE Id = :missionId
                LIMIT 1
            ];
        } catch (Exception e) {
            return;
        }

        Gestionnaire_API_Mapping__mdt mapRow = resolveMapping(m);
        if (mapRow == null) {
            updateApiStatus(
                missionId,
                null,
                'Skipped',
                'Aucun mapping Gestionnaire_API_Mapping pour prestataire=' +
                    m.Type_Prestataire__c +
                    ', branche=' +
                    m.Branche__c +
                    ', nature=' +
                    m.Nature_Mission__c
            );
            return;
        }

        String validationErr = MissionGestionnaireReferentialService.validateBeforeSync(m, cfg);
        if (String.isNotBlank(validationErr)) {
            updateApiStatus(missionId, null, 'ValidationError', validationErr);
            return;
        }

        List<Object> personRefs = new List<Object>();
        String personnesFieldAfter = null;
        if (isAtMapping(mapRow)) {
            MissionGestionnaireAssuredService.AssuredRegistrationResult assuredResult =
                MissionGestionnaireAssuredService.preparePersonsForAtMission(m);
            if (String.isNotBlank(assuredResult.errorMessage)) {
                updateApiStatus(missionId, null, 'AssuredError', truncate(assuredResult.errorMessage, 32768));
                return;
            }
            personRefs = assuredResult.personRefsForMissionPost != null
                ? assuredResult.personRefsForMissionPost
                : new List<Object>();
            personnesFieldAfter = assuredResult.persistedFieldValue;
        }

        String body;
        try {
            body = buildJsonBody(m, mapRow, gestionnaireId, cfg, personRefs);
        } catch (Exception e) {
            updateApiStatus(missionId, null, 'PayloadError', truncate(e.getMessage(), 32768));
            return;
        }

        String path = buildSelfMissionningPath(mapRow);
        HttpRequest req = new HttpRequest();
        req.setEndpoint(NAMED_CREDENTIAL + '/' + path);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json; charset=UTF-8');
        req.setTimeout(120000);
        req.setBody(body);

        HttpResponse res;
        try {
            res = new Http().send(req);
        } catch (Exception e) {
            updateApiStatus(missionId, null, 'CalloutError', truncate(e.getMessage(), 32768));
            return;
        }

        Integer code = res.getStatusCode();
        if (code >= 200 && code < 300) {
            String responseBody = res.getBody();
            String numeroMission = MissionMessagingUtil.extractNumeroMission(responseBody);
            updateApiStatus(missionId, numeroMission, 'SUCCESS', null, personnesFieldAfter);
        } else {
            String err = formatApiError(res);
            updateApiStatus(missionId, null, 'HTTP_' + code, err);
        }
    }

    private static Gestionnaire_API_Mapping__mdt resolveMapping(Mission__c m) {
        if (m == null || String.isBlank(m.Type_Prestataire__c) || String.isBlank(m.Branche__c) || String.isBlank(m.Nature_Mission__c)) {
            return null;
        }
        String brancheKey = normalizeBrancheForMapping(m.Branche__c);
        for (Gestionnaire_API_Mapping__mdt row : getMappings()) {
            if (!row.Actif__c) {
                continue;
            }
            if (equalsIc(row.Type_Prestataire__c, m.Type_Prestataire__c)
                && equalsIc(row.Branche__c, brancheKey)
                && equalsIc(row.Nature_De_Mission__c, m.Nature_Mission__c)) {
                return row;
            }
        }
        return null;
    }

    /** Alias branche portail / org → clé CMDT Gestionnaire_API_Mapping__mdt.Branche__c */
    private static String normalizeBrancheForMapping(String branche) {
        if (String.isBlank(branche)) {
            return branche;
        }
        String b = branche.trim();
        if (b.equalsIgnoreCase('ST') || b.equalsIgnoreCase('Sante')) {
            return 'Santé';
        }
        return b;
    }

    private static List<Gestionnaire_API_Mapping__mdt> getMappings() {
        if (mappingCache == null) {
            mappingCache = [
                SELECT
                    DeveloperName,
                    Actif__c,
                    Type_Prestataire__c,
                    Branche__c,
                    Nature_De_Mission__c,
                    Api_Nature__c,
                    Path_Branch_Slug__c,
                    Path_Role_Slug__c
                FROM Gestionnaire_API_Mapping__mdt
                WHERE Actif__c = TRUE
            ];
        }
        return mappingCache;
    }

    private static Boolean equalsIc(String a, String b) {
        if (a == null || b == null) {
            return false;
        }
        return a.equalsIgnoreCase(b);
    }

    private static String buildSelfMissionningPath(Gestionnaire_API_Mapping__mdt mapRow) {
        String branch = mapRow.Path_Branch_Slug__c != null ? mapRow.Path_Branch_Slug__c.trim() : '';
        String role = mapRow.Path_Role_Slug__c != null ? mapRow.Path_Role_Slug__c.trim() : 'medecin';
        if (String.isBlank(branch)) {
            return SELF_MISSIONNING_PATH;
        }
        return SELF_MISSIONNING_PATH + '/' + branch + '/' + role;
    }

    private static Boolean isAtMapping(Gestionnaire_API_Mapping__mdt mapRow) {
        if (mapRow == null || String.isBlank(mapRow.Path_Branch_Slug__c)) {
            return false;
        }
        return mapRow.Path_Branch_Slug__c.trim().equalsIgnoreCase('at');
    }

    private static String buildJsonBody(
        Mission__c m,
        Gestionnaire_API_Mapping__mdt mapRow,
        String gestionnaireId,
        Gestionnaire_Sync__mdt cfg,
        List<Object> personRefs
    ) {
        String branchSlug = mapRow.Path_Branch_Slug__c != null ? mapRow.Path_Branch_Slug__c.toLowerCase() : '';
        if (String.isBlank(branchSlug)) {
            branchSlug = inferBranchSlug(m.Branche__c);
        }
        if (branchSlug == 'sante') {
            return buildJsonBodySante(m, mapRow, gestionnaireId, cfg);
        }
        if (branchSlug == 'at') {
            return buildJsonBodyAt(m, mapRow, gestionnaireId, cfg, personRefs);
        }
        throw new IllegalArgumentException(
            'Branche non supportée pour self-missionning : ' + m.Branche__c
        );
    }

    private static String inferBranchSlug(String branche) {
        if (String.isBlank(branche)) {
            return '';
        }
        if (branche.equalsIgnoreCase('AT')) {
            return 'at';
        }
        if (branche.equalsIgnoreCase('Santé') || branche.equalsIgnoreCase('Sante') || branche.equalsIgnoreCase('ST')) {
            return 'sante';
        }
        return '';
    }

    /** Spec : POST /missions/self-missionning/sante/medecin */
    private static String buildJsonBodySante(
        Mission__c m,
        Gestionnaire_API_Mapping__mdt mapRow,
        String gestionnaireId,
        Gestionnaire_Sync__mdt cfg
    ) {
        Map<String, Object> root = new Map<String, Object>();
        putRequiredNature(root, mapRow);
        String company = coalesce(m.Nom_societe__c, defaultNomSociete(cfg));
        if (String.isNotBlank(company)) {
            root.put('companyName', company);
        }
        String police = resolvePoliceNumber(m, cfg);
        if (String.isNotBlank(police)) {
            root.put('policeNumber', police);
        }
        root.put('startTime', formatTimeIso(m.Heure_debut_passage__c));
        root.put('endTime', formatTimeIso(m.Heure_fin_passage__c));
        Integer n = m.Nombre_dossiers__c != null ? Integer.valueOf(m.Nombre_dossiers__c.intValue()) : 0;
        root.put('numberOfFiles', n);
        if (String.isNotBlank(gestionnaireId)) {
            root.put('gestionnaireId', gestionnaireId);
        }
        return JSON.serialize(root);
    }

    /** Spec : POST /missions/self-missionning/at/medecin */
    private static String buildJsonBodyAt(
        Mission__c m,
        Gestionnaire_API_Mapping__mdt mapRow,
        String gestionnaireId,
        Gestionnaire_Sync__mdt cfg,
        List<Object> personRefs
    ) {
        Map<String, Object> root = new Map<String, Object>();
        putRequiredNature(root, mapRow);
        String sinistreType = coalesce(m.Type_Sinistre__c, defaultTypeSinistre(cfg));
        if (String.isNotBlank(sinistreType)) {
            root.put('sinistreType', sinistreType);
        }
        String police = resolvePoliceNumber(m, cfg);
        if (String.isNotBlank(police)) {
            root.put('policeNumber', police);
        }
        // Important: quand la validation référentiel police/sinistre est désactivée (envoyerNumeroPoliceApi=false),
        // on ne doit pas injecter un sinistre "par défaut" (souvent valeur de test) qui provoquerait des 404 côté API.
        // On envoie alors le sinistre uniquement si l'utilisateur l'a renseigné sur la mission.
        String sinistreNum = MissionGestionnaireSyncService.envoyerNumeroPoliceApi()
            ? coalesce(m.Numero_sinistre__c, defaultNumeroSinistre(cfg))
            : (String.isNotBlank(m.Numero_sinistre__c) ? m.Numero_sinistre__c : null);
        if (String.isNotBlank(sinistreNum)) {
            root.put('sinistreNumber', sinistreNum);
        }
        root.put('occurrenceDate', formatDateIso(resolveDate(m.Date_survenance__c)));
        root.put('nominationDate', formatDateIso(resolveDate(m.Date_nomination__c)));
        if (String.isNotBlank(m.Reference_dossier_prestataire__c)) {
            root.put('providerFileNumber', m.Reference_dossier_prestataire__c);
            root.put('dossierReference', m.Reference_dossier_prestataire__c);
        }
        root.put('startTime', formatTimeIso(m.Heure_debut_passage__c));
        root.put('endTime', formatTimeIso(m.Heure_fin_passage__c));
        Integer nAt = m.Nombre_dossiers__c != null ? Integer.valueOf(m.Nombre_dossiers__c.intValue()) : 0;
        root.put('numberOfFiles', nAt);
        if (personRefs != null && !personRefs.isEmpty()) {
            root.put('persons', personRefs);
        }
        if (String.isNotBlank(gestionnaireId)) {
            root.put('gestionnaireId', gestionnaireId);
        }
        return JSON.serialize(root);
    }

    /** Enum MissionNatureEnum côté gestionnaire (CMDT + repli anciennes valeurs). */
    private static void putRequiredNature(Map<String, Object> root, Gestionnaire_API_Mapping__mdt mapRow) {
        String nature = resolveApiNature(mapRow);
        if (String.isBlank(nature)) {
            throw new IllegalArgumentException(
                'Api_Nature__c obligatoire dans Gestionnaire_API_Mapping (ex. MEDICAL_CONTROL, VACATION_SIEGE).'
            );
        }
        root.put('nature', nature);
    }

    private static String resolveApiNature(Gestionnaire_API_Mapping__mdt mapRow) {
        if (mapRow == null || String.isBlank(mapRow.Api_Nature__c)) {
            return null;
        }
        String n = mapRow.Api_Nature__c.trim();
        if (n.equalsIgnoreCase('AT_CONTROLE_MEDICAL')) {
            return 'MEDICAL_CONTROL';
        }
        return n;
    }

    private static String formatTimeIso(Time t) {
        if (t == null) {
            return null;
        }
        Datetime dt = Datetime.newInstance(2000, 1, 1, t.hour(), t.minute(), t.second());
        return dt.format('HH:mm:ss');
    }

    private static String coalesce(String value, String defaultValue) {
        if (String.isNotBlank(value)) {
            return value.trim();
        }
        return String.isNotBlank(defaultValue) ? defaultValue.trim() : null;
    }

    private static String defaultNumeroPolice(Gestionnaire_Sync__mdt cfg, String branche) {
        return MissionGestionnaireReferentialService.defaultPoliceForBranch(cfg, branche);
    }

    private static String defaultNomSociete(Gestionnaire_Sync__mdt cfg) {
        return cfg == null ? null : cfg.Default_Nom_Societe__c;
    }

    private static String defaultNumeroSinistre(Gestionnaire_Sync__mdt cfg) {
        return cfg == null ? null : cfg.Default_Numero_Sinistre__c;
    }

    private static String defaultTypeSinistre(Gestionnaire_Sync__mdt cfg) {
        return cfg == null ? null : cfg.Default_Type_Sinistre__c;
    }

    /**
     * Spec API : policeNumber en string.
     * Si Forcer_Numero_Police_Defaut__c (CMDT) : ignore la saisie portail (tests).
     */
    private static Boolean forcerPoliceDefaut(Gestionnaire_Sync__mdt cfg) {
        if (cfg == null) {
            return false;
        }
        try {
            Object v = cfg.get('Forcer_Numero_Police_Defaut__c');
            return v instanceof Boolean && (Boolean) v;
        } catch (Exception e) {
            return false;
        }
    }

    private static String resolvePoliceNumber(Mission__c m, Gestionnaire_Sync__mdt cfg) {
        if (String.isNotBlank(m.Numero_police__c)) {
            return formatPoliceNumberForApi(m.Numero_police__c);
        }
        if (!ENVOYER_NUMERO_POLICE_API) {
            return null;
        }
        if (forcerPoliceDefaut(cfg)) {
            return formatPoliceNumberForApi(defaultNumeroPolice(cfg, m.Branche__c));
        }
        return null;
    }

    /** Date mission ou aujourd'hui si absente (évite null côté API). */
    private static Date resolveDate(Date d) {
        return d != null ? d : Date.today();
    }

    private static String formatPoliceNumberForApi(String raw) {
        if (String.isBlank(raw)) {
            return null;
        }
        return raw.trim();
    }

    private static String formatDateIso(Date d) {
        if (d == null) {
            return null;
        }
        Datetime dt = Datetime.newInstanceGmt(d.year(), d.month(), d.day());
        return dt.formatGmt('yyyy-MM-dd');
    }

    private static void updateApiStatus(
        Id missionId,
        String numeroMission,
        String statut,
        String erreur
    ) {
        updateApiStatus(missionId, numeroMission, statut, erreur, null);
    }

    private static void updateApiStatus(
        Id missionId,
        String numeroMission,
        String statut,
        String erreur,
        String personnesImpliqueesAfterSync
    ) {
        String nm20 = truncateNumeroMission2(numeroMission);
        Mission__c upd = new Mission__c(
            Id = missionId,
            Statut_API__c = truncate(statut, 255),
            Erreur_API__c = erreur
        );
        if (hasNumeroMission2Field() && String.isNotBlank(nm20)) {
            upd.put('Numero_mission2__c', nm20);
        }
        if (String.isNotBlank(personnesImpliqueesAfterSync)) {
            upd.put('Personnes_impliquees__c', personnesImpliqueesAfterSync);
        }
        try {
            update upd;
        } catch (Exception e) {
            // FLS / droits : ne pas relancer
        }
    }

    private static Boolean hasNumeroMission2Field() {
        return Schema.SObjectType.Mission__c.fields.getMap().containsKey('Numero_mission2__c');
    }

    private static String truncateNumeroMission2(String s) {
        return truncate(s, 20);
    }

    private static String formatApiError(HttpResponse res) {
        String body = res != null ? res.getBody() : '';
        if (String.isNotBlank(body) && body.contains('Nature de mission est obligatoire')) {
            return truncate(
                'Le champ nature est absent ou invalide dans le mapping API (Gestionnaire_API_Mapping.Api_Nature__c). ' +
                'Valeurs attendues : MEDICAL_CONTROL, VACATION_SIEGE, CARE_AND_SUPPORT, etc. Détail : ' +
                res.getStatus() + ' ' + body,
                32768
            );
        }
        if (String.isNotBlank(body) && body.contains('Police non trouv')) {
            return truncate(
                'Le numéro de police n\'existe pas dans le référentiel gestionnaire. Détail : ' +
                res.getStatus() + ' ' + body,
                32768
            );
        }
        return truncate(res.getStatus() + ' ' + body, 32768);
    }

    private static String truncate(String s, Integer maxLen) {
        if (s == null) {
            return null;
        }
        if (maxLen == null || s.length() <= maxLen) {
            return s;
        }
        return s.substring(0, maxLen);
    }
}
