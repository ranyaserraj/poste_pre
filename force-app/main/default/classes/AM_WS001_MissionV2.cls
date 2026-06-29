/**
 * @class       AM_WS001_MissionV2
 * @description REST Resource — point d'entrée UNIQUE pour la création de mission
 *              via le Composite Strategy Pattern v2.
 *
 *              Ce unique endpoint remplace les anciens WS002 (Direct RD) et
 *              WS003 (Médecin AT) : un seul endpoint gère tous les types
 *              de prestataires et toutes les branches via la Factory composite.
 *
 *              URL d'accès :
 *                POST [SalesforceBaseUrl]/services/apexrest/am/missions/v2
 *
 *              Flux :
 *                BFF → POST → AM_WS001_MissionV2
 *                           → AM_MissionService.createMission(req)
 *                           → AM_MissionStrategyFactory.getStrategy(type, branche)
 *                           → strategy.validate() + enrich()
 *                           → insert Mission__c + liens documents
 *                           → EventBus.publish(MissionCreee__e)
 *                           → HTTP 201 + AM_MissionCreateResponse
 *
 *              Codes HTTP :
 *                201 → Mission créée avec succès
 *                400 → Body absent ou JSON invalide
 *                422 → Violation de règle métier (AM_MissionException)
 *                500 → Erreur interne inattendue
 *
 *              Authentification : OAuth 2.0 JWT Bearer (Connected App — profil
 *              Integration User avec droits Create sur Mission__c uniquement).
 *
 * @pattern     Facade — aucune logique métier, délégation totale au Service.
 * @layer       Couche 1 — REST Resource
 * @prefix      AM_ / WS (Web Service)
 *
 * @see         AM_MissionService
 * @see         AM_MissionCreateRequest
 * @see         AM_MissionCreateResponse
 * @see         AM_MissionStrategyFactory
 *
 * @author      MissionLife360
 * @version     2.0
 * @date        2025
 */
@RestResource(urlMapping='/am/missions/v2/*')
global without sharing class AM_WS001_MissionV2 {

    // ─── Endpoint POST ────────────────────────────────────────────────────────

    /**
     * Crée une mission via le Composite Strategy Pattern.
     *
     * @httpMethod  POST
     * @url         /services/apexrest/am/missions/v2
     *
     * ─────────────────────────────────────────────────────────────────────────
     * Exemple requête — Missionnement direct RD :
     * {
     *   "typePrestataire"    : "Direct",
     *   "prestataireId"      : "001XXXXXXXXXXXX",
     *   "brancheMission"     : "RD",
     *   "natureMission"      : "Demande d'expertise classique",
     *   "numeroPolice"       : "POL-9876543",
     *   "codeIntermediaire"  : "INT-001",
     *   "numSinistre"        : "SIN-2025-001234",
     *   "codeProduit"        : "AUTO-MATERIEL",
     *   "dateCreationMission": "2025-06-01",
     *   "sinistreNonOuvert"  : false,
     *   "listeDocuments"     : [
     *     { "idDocument": "069XXXX", "typologieDocument": "Rapport" }
     *   ]
     * }
     *
     * ─────────────────────────────────────────────────────────────────────────
     * Exemple requête — Médecin AT (expertise) :
     * {
     *   "typePrestataire"      : "Médecin",
     *   "prestataireId"        : "001YYYYYYYYYYYYY",
     *   "brancheMission"       : "Sinistres Accident de travail",
     *   "natureMission"        : "Expertise médicale AT",
     *   "numeroPolice"         : "POL-AT-98765",
     *   "numSinistre"          : "SIN-AT-2025-005678",
     *   "dateCreationMission"  : "2025-06-01",
     *   "dateAccident"         : "2025-03-15",
     *   "natureAccidentTravail": "Accident sur lieu de travail",
     *   "sinistreNonOuvert"    : false,
     *   "listeDocuments"       : [
     *     { "idDocument": "069ZZZZ", "typologieDocument": "Certificat médical initial" }
     *   ]
     * }
     *
     * ─────────────────────────────────────────────────────────────────────────
     * Exemple requête — Médecin AT (consolidation) :
     * {
     *   "typePrestataire"      : "Médecin",
     *   "prestataireId"        : "001YYYYYYYYYYYYY",
     *   "brancheMission"       : "Sinistres Accident de travail",
     *   "natureMission"        : "Consolidation AT",
     *   "numMissionInitiale"   : "MSN-2025-00042",
     *   "dateConsolidation"    : "2025-08-30",
     *   "dateAccident"         : "2025-03-15",
     *   "natureAccidentTravail": "Accident sur lieu de travail",
     *   "tauxIPP"              : 15.0,
     *   "dateIPP"              : "2025-08-15",
     *   "renteAT"              : 12500.00,
     *   "sinistreNonOuvert"    : false
     * }
     *
     * ─────────────────────────────────────────────────────────────────────────
     * Exemple réponse succès (HTTP 201) :
     * {
     *   "succes"        : true,
     *   "sfId"          : "a0BXXXXXXXXXXXX",
     *   "numeroMission" : "MSN-2025-00043",
     *   "statut"        : "Initiée",
     *   "errorCode"     : null,
     *   "messageErreur" : null
     * }
     *
     * Exemple réponse erreur métier (HTTP 422) :
     * {
     *   "succes"        : false,
     *   "sfId"          : null,
     *   "numeroMission" : null,
     *   "statut"        : null,
     *   "errorCode"     : "DATE_ACCIDENT_REQUISE",
     *   "messageErreur" : "La date d'accident est obligatoire pour Médecin AT."
     * }
     */
    @HttpPost
    global static void doCreate() {

        RestRequest  req = RestContext.request;
        RestResponse res = RestContext.response;

        res.addHeader('Content-Type', 'application/json');

        // ── Garde : body absent ────────────────────────────────────────────────
        if (req.requestBody == null || String.isBlank(req.requestBody.toString())) {
            res.statusCode   = 400;
            res.responseBody = Blob.valueOf(JSON.serialize(
                new AM_MissionCreateResponse('BODY_ABSENT', 'Corps de la requête absent ou vide.')
            ));
            return;
        }

        // ── Désérialisation ────────────────────────────────────────────────────
        AM_MissionCreateRequest missionReq;
        try {
            missionReq = (AM_MissionCreateRequest) JSON.deserialize(
                req.requestBody.toString(),
                AM_MissionCreateRequest.class
            );
        } catch (JSONException jsonEx) {
            res.statusCode   = 400;
            res.responseBody = Blob.valueOf(JSON.serialize(
                new AM_MissionCreateResponse('JSON_INVALIDE', 'JSON invalide : ' + jsonEx.getMessage())
            ));
            return;
        }

        // ── Validation des champs obligatoires transverses ────────────────────
        try {
            AM_MissionService.validerChampsObligatoires(missionReq);
        } catch (AM_MissionException valEx) {
            res.statusCode   = 422;
            res.responseBody = Blob.valueOf(JSON.serialize(
                new AM_MissionCreateResponse(valEx)
            ));
            return;
        }

        // ── Délégation au Service ──────────────────────────────────────────────
        try {
            AM_MissionCreateResponse response = AM_MissionService.createMission(missionReq);
            res.statusCode   = 201;
            res.responseBody = Blob.valueOf(JSON.serialize(response));

        } catch (AM_MissionException missionEx) {
            res.statusCode   = 422;
            res.responseBody = Blob.valueOf(JSON.serialize(
                new AM_MissionCreateResponse(missionEx)
            ));
        } catch (Exception ex) {
            res.statusCode   = 500;
            res.responseBody = Blob.valueOf(JSON.serialize(
                new AM_MissionCreateResponse('INTERNAL_ERROR', ex.getMessage())
            ));
        }
    }

    @HttpGet
global static void doGet() {

    RestRequest  req = RestContext.request;
    RestResponse res = RestContext.response;

    res.addHeader('Content-Type', 'application/json');

    String prestataireId = req.params.get('prestataireId');
    String numeroMission = req.params.get('numeroMission');

    if (String.isBlank(prestataireId) && String.isBlank(numeroMission)) {
        res.statusCode   = 400;
        res.responseBody = Blob.valueOf(JSON.serialize(new Map<String, String>{
            'errorCode'     => 'PARAMS_MANQUANTS',
            'messageErreur' => 'Au moins un paramètre requis : prestataireId ou numeroMission.'
        }));
        return;
    }

    try {
        // Construire les filtres D'ABORD
        List<String> filters = new List<String>();
        if (String.isNotBlank(prestataireId)) {
            filters.add('Prestataire__c = \'' + String.escapeSingleQuotes(prestataireId) + '\'');
        }
        if (String.isNotBlank(numeroMission)) {
            filters.add('Numero_mission__c = \'' + String.escapeSingleQuotes(numeroMission) + '\'');
        }

        // Construire la query APRÈS
        String query =
            'SELECT Id, Numero_mission__c, Statut__c, ' +
            'Type_Prestataire__c, Branche__c, Nature_Mission__c, ' +
            'Prestataire__c ' +
            'FROM Mission__c';

        if (!filters.isEmpty()) {
            query += ' WHERE ' + String.join(filters, ' AND ');
        }

        query += ' ORDER BY CreatedDate DESC LIMIT 50';

        List<Mission__c> missions = Database.query(query);

        if (missions.isEmpty()) {
            res.statusCode   = 404;
            res.responseBody = Blob.valueOf(JSON.serialize(new Map<String, String>{
                'errorCode'     => 'NOT_FOUND',
                'messageErreur' => 'Aucune mission trouvée pour ces paramètres.'
            }));
            return;
        }

        res.statusCode   = 200;
        res.responseBody = Blob.valueOf(JSON.serialize(missions));

    } catch (Exception ex) {
        res.statusCode   = 500;
        res.responseBody = Blob.valueOf(JSON.serialize(new Map<String, String>{
            'errorCode'     => 'INTERNAL_ERROR',
            'messageErreur' => ex.getMessage()
        }));
    }
}
}