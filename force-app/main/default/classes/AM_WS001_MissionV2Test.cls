/**
 * @class       AM_WS001_MissionV2Test
 * @description Tests unitaires pour le Composite Strategy Pattern v2.
 *              Utilise uniquement les champs Mission__c / Account existants dans l'org.
 *
 * @author      MissionLife360
 * @version     2.0
 * @date        2025
 */
@IsTest
private class AM_WS001_MissionV2Test {

    // ─── @TestSetup ───────────────────────────────────────────────────────────

    @TestSetup
    static void setupData() {
        insert new Account(Name = 'Dr. Mehdi Expert AT');
        insert new Account(Name = 'Me Laila Avocate');
        insert new Account(Name = 'Expert RD Samir');
    }

    // ─── Helpers ──────────────────────────────────────────────────────────────

    private static Account getMedecin() {
        return [SELECT Id FROM Account WHERE Name = 'Dr. Mehdi Expert AT' LIMIT 1];
    }

    private static AM_MissionCreateRequest buildMedecinAT() {
        AM_MissionCreateRequest req = new AM_MissionCreateRequest();
        req.typePrestataire       = 'Médecin';
        req.prestataireId         = getMedecin().Id;
        req.brancheMission        = 'Sinistres Accident de travail';
        req.natureMission         = 'Expertise médicale AT';
        req.numeroPolice          = 'POL-AT-V2-TEST';
        req.numSinistre           = 'SIN-AT-V2-TEST-001';
        req.dateCreationMission   = '2025-06-01';
        req.dateAccident          = '2025-03-15';
        req.natureAccidentTravail = 'Accident sur lieu de travail';
        req.sinistreNonOuvert     = false;
        req.listeDocuments        = new List<AM_MissionCreateRequest.AM_DocumentRef>();
        return req;
    }

    private static RestResponse simulerPost(Object payload) {
        RestContext.request  = new RestRequest();
        RestContext.response = new RestResponse();
        RestContext.request.requestBody = Blob.valueOf(JSON.serialize(payload));
        RestContext.request.httpMethod  = 'POST';
        AM_WS001_MissionV2.doCreate();
        return RestContext.response;
    }

    private static AM_MissionCreateResponse parseReponse(RestResponse res) {
        return (AM_MissionCreateResponse) JSON.deserialize(
            res.responseBody.toString(),
            AM_MissionCreateResponse.class
        );
    }

    // ═════════════════════════════════════════════════════════════════════════
    // 1. REST Resource — HTTP
    // ═════════════════════════════════════════════════════════════════════════

    @IsTest
    static void testRest_succes_medecinAT_retourne201() {
        AM_MissionCreateRequest req = buildMedecinAT();

        Test.startTest();
        RestResponse res = simulerPost(req);
        Test.stopTest();

        System.assertEquals(201, res.statusCode, 'HTTP 201 attendu');
        AM_MissionCreateResponse resp = parseReponse(res);
        System.assertEquals(true,      resp.succes,       'succes = true attendu');
        System.assertNotEquals(null,   resp.sfId,         'sfId doit être renseigné');
        System.assertEquals('Initiée', resp.statut,       'Statut = Initiée attendu');
        System.assertEquals(null,      resp.messageErreur,'Pas d\'erreur attendue');
    }

    @IsTest
    static void testRest_bodyAbsent_retourne400() {
        RestContext.request  = new RestRequest();
        RestContext.response = new RestResponse();
        RestContext.request.requestBody = null;

        Test.startTest();
        AM_WS001_MissionV2.doCreate();
        Test.stopTest();

        System.assertEquals(400, RestContext.response.statusCode);
        AM_MissionCreateResponse resp = parseReponse(RestContext.response);
        System.assertEquals('BODY_ABSENT', resp.errorCode);
    }

    @IsTest
    static void testRest_jsonInvalide_retourne400() {
        RestContext.request  = new RestRequest();
        RestContext.response = new RestResponse();
        RestContext.request.requestBody = Blob.valueOf('{ invalid }');

        Test.startTest();
        AM_WS001_MissionV2.doCreate();
        Test.stopTest();

        System.assertEquals(400, RestContext.response.statusCode);
        AM_MissionCreateResponse resp = parseReponse(RestContext.response);
        System.assertEquals('JSON_INVALIDE', resp.errorCode);
    }

    @IsTest
    static void testRest_typePrestataireManquant_retourne422() {
        AM_MissionCreateRequest req = buildMedecinAT();
        req.typePrestataire = null;

        Test.startTest();
        RestResponse res = simulerPost(req);
        Test.stopTest();

        System.assertEquals(422, res.statusCode);
        AM_MissionCreateResponse resp = parseReponse(res);
        System.assertEquals('TYPE_PRESTATAIRE_REQUIS', resp.errorCode);
    }

    @IsTest
    static void testRest_brancheMissionManquante_retourne422() {
        AM_MissionCreateRequest req = buildMedecinAT();
        req.brancheMission = null;

        Test.startTest();
        RestResponse res = simulerPost(req);
        Test.stopTest();

        System.assertEquals(422, res.statusCode);
        AM_MissionCreateResponse resp = parseReponse(res);
        System.assertEquals('BRANCHE_MISSION_REQUISE', resp.errorCode);
    }

    // ═════════════════════════════════════════════════════════════════════════
    // 2. Factory — résolution strategy
    // ═════════════════════════════════════════════════════════════════════════

    @IsTest
    static void testFactory_medecinAT_retourneSubStrategy() {
        Test.startTest();
        AM_AbstractMissionStrategy strat =
            AM_MissionStrategyFactory.getStrategy('Médecin', 'Sinistres Accident de travail');
        Test.stopTest();

        System.assertNotEquals(null, strat, 'Base strategy non nulle attendue');
        System.assertNotEquals(null, strat.subStrategy, 'Sub-strategy AT attendue');
        System.assert(strat.subStrategy instanceof AM_MedecinATSubStrategy);
    }

    @IsTest
    static void testFactory_medecinRC_retourneSubStrategy() {
        Test.startTest();
        AM_AbstractMissionStrategy strat =
            AM_MissionStrategyFactory.getStrategy('Médecin', 'Responsabilité Civile');
        Test.stopTest();

        System.assertNotEquals(null, strat.subStrategy, 'Sub-strategy RC attendue');
    }

    @IsTest
    static void testFactory_medecinCorpo_retourneSubStrategy() {
        Test.startTest();
        AM_AbstractMissionStrategy strat =
            AM_MissionStrategyFactory.getStrategy('Médecin', 'Corporel et Santé');
        Test.stopTest();

        System.assertNotEquals(null, strat.subStrategy);
    }

    @IsTest
    static void testFactory_typeInconnu_throwsMissionException() {
        Test.startTest();
        try {
            AM_MissionStrategyFactory.getStrategy('TypeInexistant', 'AT');
            System.assert(false, 'Exception attendue');
        } catch (AM_MissionException ex) {
            System.assertEquals('TYPE_PRESTATAIRE_INCONNU', ex.errorCode);
        }
        Test.stopTest();
    }

    @IsTest
    static void testFactory_brancheSansSubStrategy_subStrategyNull() {
        Test.startTest();
        AM_AbstractMissionStrategy strat =
            AM_MissionStrategyFactory.getStrategy('Médecin', 'Automobile');
        Test.stopTest();

        System.assertEquals(null, strat.subStrategy,
            'subStrategy doit être null si combinaison non enregistrée');
    }

    // ═════════════════════════════════════════════════════════════════════════
    // 3. Strategy Médecin — validateSpecifique
    // ═════════════════════════════════════════════════════════════════════════

    @IsTest
    static void testMedecinStrategy_brancheInvalide_throwsException() {
        AM_MissionCreateRequest req = buildMedecinAT();
        req.brancheMission = 'Automobile';

        Test.startTest();
        try {
            AM_MedecinMissionStrategy strat = new AM_MedecinMissionStrategy();
            strat.validate(req);
            System.assert(false, 'Exception attendue');
        } catch (AM_MissionException ex) {
            System.assertEquals('BRANCHE_MEDECIN_INVALIDE', ex.errorCode);
        }
        Test.stopTest();
    }

    @IsTest
    static void testMedecinStrategy_consolidationSansMere_throwsException() {
        AM_MissionCreateRequest req = buildMedecinAT();
        req.natureMission         = 'Consolidation AT';
        req.numMissionInitiale    = null;
        req.dateConsolidation     = '2025-08-30';
        req.dateAccident          = '2025-03-15';
        req.natureAccidentTravail = 'Accident sur lieu de travail';

        Test.startTest();
        try {
            AM_AbstractMissionStrategy strat =
                AM_MissionStrategyFactory.getStrategy('Médecin', 'Sinistres Accident de travail');
            strat.validate(req);
            System.assert(false, 'Exception attendue');
        } catch (AM_MissionException ex) {
            System.assertEquals('NUM_MISSION_INITIALE_REQUIS', ex.errorCode);
        }
        Test.stopTest();
    }

    // ═════════════════════════════════════════════════════════════════════════
    // 4. Sub-strategy MedecinAT — validate
    // ═════════════════════════════════════════════════════════════════════════

    @IsTest
    static void testMedecinATSub_dateAccidentManquante_throwsException() {
        AM_MissionCreateRequest req = buildMedecinAT();
        req.dateAccident = null;

        Test.startTest();
        try {
            AM_MedecinATSubStrategy sub = new AM_MedecinATSubStrategy();
            sub.validate(req);
            System.assert(false, 'Exception attendue');
        } catch (AM_MissionException ex) {
            System.assertEquals('DATE_ACCIDENT_REQUISE', ex.errorCode);
        }
        Test.stopTest();
    }

    @IsTest
    static void testMedecinATSub_natureAccidentInvalide_throwsException() {
        AM_MissionCreateRequest req = buildMedecinAT();
        req.natureAccidentTravail = 'Nature inconnue';

        Test.startTest();
        try {
            AM_MedecinATSubStrategy sub = new AM_MedecinATSubStrategy();
            sub.validate(req);
            System.assert(false, 'Exception attendue');
        } catch (AM_MissionException ex) {
            System.assertEquals('NATURE_ACCIDENT_INVALIDE', ex.errorCode);
        }
        Test.stopTest();
    }

    @IsTest
    static void testMedecinATSub_consolidationSansDate_throwsException() {
        AM_MissionCreateRequest req = buildMedecinAT();
        req.natureMission     = 'Consolidation AT';
        req.dateConsolidation = null;

        Test.startTest();
        try {
            AM_MedecinATSubStrategy sub = new AM_MedecinATSubStrategy();
            sub.validate(req);
            System.assert(false, 'Exception attendue');
        } catch (AM_MissionException ex) {
            System.assertEquals('DATE_CONSOLIDATION_REQUISE', ex.errorCode);
        }
        Test.stopTest();
    }

    @IsTest
    static void testMedecinATSub_tauxIPPHorsLimite_throwsException() {
        AM_MissionCreateRequest req = buildMedecinAT();
        req.tauxIPP = 150;

        Test.startTest();
        try {
            AM_MedecinATSubStrategy sub = new AM_MedecinATSubStrategy();
            sub.validate(req);
            System.assert(false, 'Exception attendue');
        } catch (AM_MissionException ex) {
            System.assertEquals('TAUX_IPP_INVALIDE', ex.errorCode);
        }
        Test.stopTest();
    }

    @IsTest
    static void testMedecinATSub_depotCheque_sansDateAccident_pasErreur() {
        AM_MissionCreateRequest req = buildMedecinAT();
        req.natureMission         = 'Dépôt de chèque CDRA';
        req.dateAccident          = null;
        req.natureAccidentTravail = null;

        Test.startTest();
        Boolean exceptionLevee = false;
        try {
            AM_MedecinATSubStrategy sub = new AM_MedecinATSubStrategy();
            sub.validate(req);
        } catch (AM_MissionException ex) {
            exceptionLevee = true;
        }
        Test.stopTest();

        System.assertEquals(false, exceptionLevee,
            'Dépôt de chèque CDRA ne doit pas exiger dateAccident');
    }

    // ═════════════════════════════════════════════════════════════════════════
    // 5. Service — création end-to-end
    // ═════════════════════════════════════════════════════════════════════════

    @IsTest
    static void testService_medecinAT_expertise_succes() {
        AM_MissionCreateRequest req = buildMedecinAT();

        Test.startTest();
        AM_MissionCreateResponse resp = AM_MissionService.createMission(req);
        Test.stopTest();

        System.assertEquals(true, resp.succes);
        System.assertNotEquals(null, resp.sfId);
        System.assertEquals('Initiée', resp.statut);

        Mission__c created = [
            SELECT Id, Statut__c, Branche__c, Nature_Mission__c, Date_survenance__c
            FROM   Mission__c
            WHERE  Id = :resp.sfId
            LIMIT  1
        ];
        System.assertEquals('Initiée',                  created.Statut__c);
        System.assertEquals('AT',                        created.Branche__c);
        System.assertEquals(Date.valueOf('2025-03-15'),  created.Date_survenance__c);
    }

    @IsTest
    static void testService_typePrestataireinconnu_throwsException() {
        AM_MissionCreateRequest req = buildMedecinAT();
        req.typePrestataire = 'Inconnu';

        Test.startTest();
        try {
            AM_MissionService.createMission(req);
            System.assert(false, 'Exception attendue');
        } catch (AM_MissionException ex) {
            System.assertEquals('TYPE_PRESTATAIRE_INCONNU', ex.errorCode);
        }
        Test.stopTest();
    }

    // ═════════════════════════════════════════════════════════════════════════
    // 6. Domain — enrichCommun
    // ═════════════════════════════════════════════════════════════════════════

    @IsTest
    static void testDomain_enrichCommun_statut_forceInitiee() {
        AM_MissionCreateRequest req = buildMedecinAT();
        Mission__c m = new Mission__c();

        Test.startTest();
        AM_MissionDomain.enrichCommun(m, req);
        Test.stopTest();

        System.assertEquals('Initiée',       m.Statut__c,
            'Statut doit être forcé à Initiée par le Domain');
        System.assertEquals('AT',            m.Branche__c);
        System.assertEquals('Medecin',       m.Type_Prestataire__c);
    }

    // ═════════════════════════════════════════════════════════════════════════
    // 7. DTO — constructeurs
    // ═════════════════════════════════════════════════════════════════════════

    @IsTest
    static void testDTO_constructeurSucces() {
        AM_MissionCreateResponse resp =
            new AM_MissionCreateResponse('a0BTEST01', 'MSN-2025-00001', 'Initiée');

        System.assertEquals(true,             resp.succes);
        System.assertEquals('a0BTEST01',      resp.sfId);
        System.assertEquals('MSN-2025-00001', resp.numeroMission);
        System.assertEquals('Initiée',        resp.statut);
        System.assertEquals(null,             resp.errorCode);
    }

    @IsTest
    static void testDTO_constructeurErreurException() {
        AM_MissionException ex = new AM_MissionException('Erreur test', 'TEST_CODE');
        AM_MissionCreateResponse resp = new AM_MissionCreateResponse(ex);

        System.assertEquals(false,        resp.succes);
        System.assertEquals('TEST_CODE',  resp.errorCode);
        System.assertEquals('Erreur test', resp.messageErreur);
        System.assertEquals(null,         resp.sfId);
    }

    @IsTest
    static void testDTO_constructeurErreurGenerique() {
        AM_MissionCreateResponse resp = new AM_MissionCreateResponse('ERR_GEN', 'Msg générique');

        System.assertEquals(false,      resp.succes);
        System.assertEquals('ERR_GEN', resp.errorCode);
    }

    // ═════════════════════════════════════════════════════════════════════════
    // 8. MissionException
    // ═════════════════════════════════════════════════════════════════════════

    @IsTest
    static void testMissionException_errorCode() {
        AM_MissionException ex = new AM_MissionException('Message test', 'CODE_TEST');
        System.assertEquals('CODE_TEST',    ex.errorCode);
        System.assertEquals('Message test', ex.getMessage());
    }
}