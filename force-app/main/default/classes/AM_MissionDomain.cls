/**
 * @class       AM_MissionDomain
 * @description Domain Model centralisant l'enrichissement des champs transverses
 *              communs à TOUS les types de prestataires et TOUTES les branches.
 *
 *              Champs posés ici (sur les API names existants dans l'org) :
 *                - RecordTypeId (résolu dynamiquement par typePrestataire)
 *                - Statut__c = 'Initiée' (forcé, non surchargeable)
 *                - Prestataire__c
 *                - Type_Prestataire__c
 *                - Branche__c
 *                - Numero_police__c
 *                - Date_de_nomination__c
 *                - ParentId__c (mission mère)
 *
 * @pattern     Domain Model — champs transverses isolés du polymorphisme.
 * @layer       Couche 4d — Domain
 * @prefix      AM_ (Assurance Missions)
 *
 * @author      MissionLife360
 * @version     2.1
 * @date        2025
 */
public with sharing class AM_MissionDomain {

    private static final String STATUT_INITIAL = 'Initiée';

    // typePrestataire (label BFF) → RecordType Name sur Mission__c
    private static final Map<String, String> TYPE_PREST_RT = new Map<String, String>{
        'Médecin'   => 'Médecin',
        'Avocat'    => 'Avocat',
        'Expert RD' => 'Expert RD',
        'Clinique'  => 'Clinique',
        'Opticien'  => 'Opticien'
    };

    private static final Map<String, String> TYPE_PREST_API = new Map<String, String>{
        'Médecin'   => 'Medecin',
        'Avocat'    => 'Avocat',
        'Expert RD' => 'Expert RD'
        // Clinique et Opticien : valeur picklist à créer dans l'org si nécessaire
    };

    // brancheMission (label BFF) → API picklist Branche__c
    // RC valide dans le describe mais rejeté à runtime par le Flow 01Ifj000006Dj2L
    private static final Map<String, String> BRANCHE_API = new Map<String, String>{
        'Sinistres Accident de travail' => 'AT',
        'AT'                            => 'AT',
        'Automobile'                    => 'Autocorporel',
        'Autocorporel'                  => 'Autocorporel',
        'RD'                            => 'RD',
        'Santé'                         => 'Santé'
    };

    // Cache RecordType Name → Id (chargé une seule fois par transaction)
    private static Map<String, Id> rtIdByName {
        get {
            if (rtIdByName == null) {
                rtIdByName = new Map<String, Id>();
                for (RecordType rt : [
                    SELECT Id, Name
                    FROM   RecordType
                    WHERE  SObjectType = 'Mission__c'
                ]) {
                    rtIdByName.put(rt.Name, rt.Id);
                }
            }
            return rtIdByName;
        }
        set;
    }

    /**
     * Enrichit le SObject Mission__c avec les champs transverses communs.
     * Toujours appelé AVANT strategy.enrich() par le Service.
     *
     * @param  mission  SObject vide à enrichir (en mémoire, pas encore inséré)
     * @param  req      DTO de requête source
     */
    public static void enrichCommun(Mission__c mission, AM_MissionCreateRequest req) {

        // ── RecordType — résolu par typePrestataire ────────────────────────────
        String rtName = TYPE_PREST_RT.get(req.typePrestataire);
        if (rtName != null && rtIdByName.containsKey(rtName)) {
            mission.RecordTypeId = rtIdByName.get(rtName);
        }

        // ── Statut forcé à Initiée (non modifiable depuis l'extérieur) ────────
        mission.Statut__c                = STATUT_INITIAL;

        // ── Prestataire ────────────────────────────────────────────────────────
        if (String.isNotBlank(req.prestataireId)) {
            mission.Prestataire__c       = (Id) req.prestataireId;
        }
        mission.Type_Prestataire__c = TYPE_PREST_API.get(req.typePrestataire);

        // ── Branche & nature ───────────────────────────────────────────────────
        mission.Branche__c               = BRANCHE_API.get(req.brancheMission);
        // Nature_Mission__c est une picklist dépendante de Branche__c — non mappée ici
        if (String.isNotBlank(req.natureMission)) {
            mission.Nature_Mission__c = req.natureMission;  // ← remplace par le vrai API name
}

        // ── Police ─────────────────────────────────────────────────────────────
        mission.Numero_police__c         = req.numeroPolice;

        // ── Dates ──────────────────────────────────────────────────────────────
        if (String.isNotBlank(req.dateNomination)) {
            mission.Date_de_nomination__c = Date.valueOf(req.dateNomination);
        }

        // ── Mission mère (expertise complémentaire / consolidation) ────────────
        if (String.isNotBlank(req.numMissionInitiale)) {
            Mission__c mere = AM_MissionSelector.findByNumero(req.numMissionInitiale);
            if (mere != null) {
                mission.ParentId__c = mere.Id;
            }
        }
    }
}