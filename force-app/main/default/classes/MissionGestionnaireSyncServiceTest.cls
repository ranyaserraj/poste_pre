@IsTest
private class MissionGestionnaireSyncServiceTest {
    private class MockHttp200 implements HttpCalloutMock {
        public String lastBody;
        public String lastAssuredBody;

        public HTTPResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            String ep = req.getEndpoint() != null ? req.getEndpoint().toLowerCase() : '';
            if (ep.contains('polices/validate') || ep.contains('polices/search')) {
                res.setStatusCode(200);
                res.setStatus('OK');
                res.setBody(
                    '{"valid":true,"message":"OK","policeId":1,"numeroPolice":"2052026000002"}'
                );
                return res;
            }
            if (ep.contains('sinistres/police')) {
                res.setStatusCode(200);
                res.setStatus('OK');
                res.setBody('[]');
                return res;
            }
            if (ep.contains('assures/salesforce')) {
                lastAssuredBody = req.getBody();
                res.setStatusCode(200);
                res.setStatus('OK');
                res.setBody('[]');
                return res;
            }
            lastBody = req.getBody();
            res.setStatusCode(200);
            res.setStatus('OK');
            res.setBody('{"id":1,"numeroMission":"202605180021","status":"PENDING"}');
            return res;
        }
    }

    private class MockHttp500 implements HttpCalloutMock {
        public HTTPResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            String ep = req.getEndpoint() != null ? req.getEndpoint().toLowerCase() : '';
            if (ep.contains('polices/validate') || ep.contains('polices/search')) {
                res.setStatusCode(200);
                res.setStatus('OK');
                res.setBody('{"valid":true,"message":"OK","policeId":1}');
                return res;
            }
            if (ep.contains('sinistres/police')) {
                res.setStatusCode(200);
                res.setStatus('OK');
                res.setBody('[]');
                return res;
            }
            res.setStatusCode(500);
            res.setStatus('Server Error');
            res.setBody('{"error":"fail"}');
            return res;
        }
    }

    private class MockHttp404 implements HttpCalloutMock {
        public HTTPResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            String ep = req.getEndpoint() != null ? req.getEndpoint().toLowerCase() : '';
            if (ep.contains('polices/validate') || ep.contains('polices/search') || ep.contains('sinistres/police')) {
                res.setStatusCode(200);
                res.setStatus('OK');
                res.setBody('{"valid":true}');
                return res;
            }
            res.setStatusCode(404);
            res.setStatus('Not Found');
            res.setBody('{"message":"Police non trouvée"}');
            return res;
        }
    }

    private class MockCalloutError implements HttpCalloutMock {
        public HTTPResponse respond(HttpRequest req) {
            throw new CalloutException('Connection refused');
        }
    }

    @IsTest
    static void shouldEnqueue_false_when_null() {
        System.assertEquals(false, MissionGestionnaireSyncService.shouldEnqueue(null));
    }

    @IsTest
    static void shouldEnqueue_true_for_sante_alias_without_accent() {
        Mission__c m = new Mission__c(
            Type_de_mission__c = 'Auto-missionnement',
            Type_Prestataire__c = 'Medecin',
            Branche__c = 'Sante',
            Nature_Mission__c = 'VSG'
        );
        System.assertEquals(true, MissionGestionnaireSyncService.shouldEnqueue(m));
    }

    @IsTest
    static void shouldEnqueue_false_when_missing_nature() {
        Mission__c m = new Mission__c(
            Type_de_mission__c = 'Auto-missionnement',
            Type_Prestataire__c = 'Medecin',
            Branche__c = 'ST'
        );
        System.assertEquals(false, MissionGestionnaireSyncService.shouldEnqueue(m));
    }

    @IsTest
    static void autoMissionnement_at_maps_assure_as_victim() {
        MockHttp200 mock = new MockHttp200();
        Test.setMock(HttpCalloutMock.class, mock);

        System.runAs(adminUser()) {
            Mission__c m = new Mission__c(
                Name = 'Test assure AT',
                RecordTypeId = medecinRecordTypeId(),
                Type_Prestataire__c = 'Medecin',
                Type_de_mission__c = 'Auto-missionnement',
                Branche__c = 'AT',
                Nature_Mission__c = 'CM',
                Numero_police__c = '2052026000002',
                Date_survenance__c = Date.today(),
                Date_nomination__c = Date.today(),
                Personnes_impliquees__c = 'Assuré|M.|Bernard|Luc||'
            );

            Test.startTest();
            insert m;
            Test.stopTest();

            System.assert(
                mock.lastBody != null && mock.lastBody.contains('VICTIM'),
                'persons complet dans POST mission : ' + mock.lastBody
            );
            System.assert(mock.lastBody.contains('Bernard'), mock.lastBody);
            System.assert(mock.lastBody.contains('idSalesforce'), mock.lastBody);
        }
    }

    @IsTest
    static void syncMission_direct_call_sets_skipped_without_mapping() {
        System.runAs(adminUser()) {
            Mission__c m = new Mission__c(
                Name = 'Direct skipped',
                RecordTypeId = medecinRecordTypeId(),
                Type_Prestataire__c = 'Medecin',
                Type_de_mission__c = 'Missionnement',
                Branche__c = 'ST',
                Nature_Mission__c = 'VSG'
            );
            insert m;
            update new Mission__c(
                Id = m.Id,
                Type_Prestataire__c = 'Avocat',
                Type_de_mission__c = 'Auto-missionnement'
            );

            MissionGestionnaireSyncService.syncMission(m.Id);

            m = [SELECT Statut_API__c, Erreur_API__c FROM Mission__c WHERE Id = :m.Id];
            System.assertEquals('Skipped', m.Statut_API__c);
            System.assert(m.Erreur_API__c != null && m.Erreur_API__c.contains('Aucun mapping'));
        }
    }

    @IsTest
    static void http_400_nature_obligatoire_formats_error() {
        Test.setMock(HttpCalloutMock.class, new MockHttp400Nature());

        System.runAs(adminUser()) {
            Mission__c m = new Mission__c(
                Name = 'Test HTTP 400 nature',
                RecordTypeId = medecinRecordTypeId(),
                Type_Prestataire__c = 'Medecin',
                Type_de_mission__c = 'Auto-missionnement',
                Branche__c = 'ST',
                Nature_Mission__c = 'VSG',
                Nombre_dossiers__c = 1
            );

            Test.startTest();
            insert m;
            Test.stopTest();

            Mission__c r = [SELECT Statut_API__c, Erreur_API__c FROM Mission__c WHERE Id = :m.Id];
            System.assertEquals('HTTP_400', r.Statut_API__c);
            System.assert(r.Erreur_API__c != null && r.Erreur_API__c.contains('Nature de mission est obligatoire'));
        }
    }

    private class MockHttp400Nature implements HttpCalloutMock {
        public HTTPResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(400);
            res.setStatus('Bad Request');
            res.setBody('{"message":"Nature de mission est obligatoire"}');
            return res;
        }
    }

    @IsTest
    static void autoMissionnement_at_sends_sinistre_when_provided() {
        MockHttp200 mock = new MockHttp200();
        Test.setMock(HttpCalloutMock.class, mock);

        System.runAs(adminUser()) {
            Mission__c m = new Mission__c(
                Name = 'Test sinistre AT',
                RecordTypeId = medecinRecordTypeId(),
                Type_Prestataire__c = 'Medecin',
                Type_de_mission__c = 'Auto-missionnement',
                Branche__c = 'AT',
                Nature_Mission__c = 'CM',
                Numero_police__c = '2052026000002',
                Numero_sinistre__c = 'SIN-USER-001',
                Date_survenance__c = Date.today(),
                Date_nomination__c = Date.today()
            );

            Test.startTest();
            insert m;
            Test.stopTest();

            System.assert(
                mock.lastBody != null && mock.lastBody.contains('SIN-USER-001'),
                'sinistreNumber attendu : ' + mock.lastBody
            );
            System.assert(
                mock.lastBody.contains('2052026000002'),
                'policeNumber attendu : ' + mock.lastBody
            );
        }
    }

    @IsTest
    static void http_404_police_formats_error_message() {
        Test.setMock(HttpCalloutMock.class, new MockHttp404());

        System.runAs(adminUser()) {
            Mission__c m = new Mission__c(
                Name = 'Test HTTP 404 police',
                RecordTypeId = medecinRecordTypeId(),
                Type_Prestataire__c = 'Medecin',
                Type_de_mission__c = 'Auto-missionnement',
                Branche__c = 'ST',
                Nature_Mission__c = 'VSG',
                Nombre_dossiers__c = 1
            );

            Test.startTest();
            insert m;
            Test.stopTest();

            Mission__c r = [SELECT Statut_API__c, Erreur_API__c FROM Mission__c WHERE Id = :m.Id];
            System.assertEquals('HTTP_404', r.Statut_API__c);
            System.assert(r.Erreur_API__c != null && r.Erreur_API__c.contains('Police non trouv'));
        }
    }

    @IsTest
    static void callout_error_sets_callout_status() {
        Test.setMock(HttpCalloutMock.class, new MockCalloutError());

        System.runAs(adminUser()) {
            Mission__c m = new Mission__c(
                Name = 'Test callout error',
                RecordTypeId = medecinRecordTypeId(),
                Type_Prestataire__c = 'Medecin',
                Type_de_mission__c = 'Auto-missionnement',
                Branche__c = 'ST',
                Nature_Mission__c = 'VSG',
                Nombre_dossiers__c = 1
            );

            Test.startTest();
            insert m;
            Test.stopTest();

            Mission__c r = [SELECT Statut_API__c, Erreur_API__c FROM Mission__c WHERE Id = :m.Id];
            System.assertEquals('CalloutError', r.Statut_API__c);
            System.assert(r.Erreur_API__c != null && r.Erreur_API__c.contains('Connection refused'));
        }
    }

    @IsTest
    static void autoMissionnement_sante_payload_includes_company_and_times() {
        MockHttp200 mock = new MockHttp200();
        Test.setMock(HttpCalloutMock.class, mock);

        System.runAs(adminUser()) {
            Mission__c m = new Mission__c(
                Name = 'Test payload santé',
                RecordTypeId = medecinRecordTypeId(),
                Type_Prestataire__c = 'Medecin',
                Type_de_mission__c = 'Auto-missionnement',
                Branche__c = 'ST',
                Nature_Mission__c = 'VSG',
                Nom_societe__c = 'ACME Santé',
                Nombre_dossiers__c = 3,
                Heure_debut_passage__c = Time.newInstance(8, 30, 0, 0),
                Heure_fin_passage__c = Time.newInstance(12, 15, 0, 0)
            );

            Test.startTest();
            insert m;
            Test.stopTest();

            System.assert(mock.lastBody != null, 'Corps JSON attendu');
            System.assert(mock.lastBody.contains('VACATION_SIEGE'), mock.lastBody);
            System.assert(mock.lastBody.contains('ACME Santé'), mock.lastBody);
            System.assert(mock.lastBody.contains('08:30:00'), mock.lastBody);
            System.assert(mock.lastBody.contains('12:15:00'), mock.lastBody);
        }
    }

    @IsTest
    static void http_500_sets_error_status() {
        Test.setMock(HttpCalloutMock.class, new MockHttp500());

        System.runAs(adminUser()) {
            Mission__c m = new Mission__c(
                Name = 'Test HTTP 500',
                RecordTypeId = medecinRecordTypeId(),
                Type_Prestataire__c = 'Medecin',
                Type_de_mission__c = 'Auto-missionnement',
                Branche__c = 'ST',
                Nature_Mission__c = 'VSG',
                Nombre_dossiers__c = 1
            );

            Test.startTest();
            insert m;
            Test.stopTest();

            Mission__c r = [SELECT Statut_API__c, Erreur_API__c FROM Mission__c WHERE Id = :m.Id];
            System.assert(r.Statut_API__c != null && r.Statut_API__c.startsWith('HTTP_'), r.Statut_API__c);
            System.assert(String.isNotBlank(r.Erreur_API__c));
        }
    }

    @IsTest
    static void shouldEnqueue_true_for_sante_st_alias() {
        Mission__c m = new Mission__c(
            Type_de_mission__c = 'Auto-missionnement',
            Type_Prestataire__c = 'Medecin',
            Branche__c = 'ST',
            Nature_Mission__c = 'VSG'
        );
        System.assertEquals(true, MissionGestionnaireSyncService.shouldEnqueue(m));
    }

    @IsTest
    static void shouldEnqueue_true_for_sante_vs_vacation_site() {
        Mission__c m = new Mission__c(
            Type_de_mission__c = 'Auto-missionnement',
            Type_Prestataire__c = 'Medecin',
            Branche__c = 'Santé',
            Nature_Mission__c = 'VS'
        );
        System.assertEquals(true, MissionGestionnaireSyncService.shouldEnqueue(m));
    }

    @IsTest
    static void shouldEnqueue_true_for_at_vct_vacation() {
        Mission__c m = new Mission__c(
            Type_de_mission__c = 'Auto-missionnement',
            Type_Prestataire__c = 'Medecin',
            Branche__c = 'AT',
            Nature_Mission__c = 'VCT'
        );
        System.assertEquals(true, MissionGestionnaireSyncService.shouldEnqueue(m));
    }

    @IsTest
    static void shouldEnqueue_false_for_non_auto() {
        Mission__c m = new Mission__c(
            Type_de_mission__c = 'Missionnement',
            Type_Prestataire__c = 'Medecin',
            Branche__c = 'Santé',
            Nature_Mission__c = 'VSG'
        );
        System.assertEquals(false, MissionGestionnaireSyncService.shouldEnqueue(m));
    }

    private static User adminUser() {
        List<User> users = [
            SELECT Id
            FROM User
            WHERE IsActive = TRUE
                AND (Profile.Name = 'System Administrator' OR Profile.Name = 'Administrateur système')
            LIMIT 1
        ];
        return users.isEmpty() ? new User(Id = UserInfo.getUserId()) : users[0];
    }

    private static Id medecinRecordTypeId() {
        for (RecordTypeInfo ri : Schema.SObjectType.Mission__c.getRecordTypeInfos()) {
            if (ri.isAvailable() && ri.getDeveloperName() == 'Medecin') {
                return ri.getRecordTypeId();
            }
        }
        return Schema.SObjectType.Mission__c.getRecordTypeInfos()[0].getRecordTypeId();
    }

    @IsTest
    static void autoMissionnement_sante_sends_police_string_as_entered() {
        MockHttp200 mock = new MockHttp200();
        Test.setMock(HttpCalloutMock.class, mock);

        System.runAs(adminUser()) {
            Mission__c m = new Mission__c(
                Name = 'Test police string',
                RecordTypeId = medecinRecordTypeId(),
                Type_Prestataire__c = 'Medecin',
                Type_de_mission__c = 'Auto-missionnement',
                Branche__c = 'ST',
                Nature_Mission__c = 'VSG',
                Numero_police__c = 'POL-SANTE-0099',
                Nombre_dossiers__c = 1
            );

            Test.startTest();
            insert m;
            Test.stopTest();

            System.assert(
                mock.lastBody != null && mock.lastBody.contains('POL-SANTE-0099'),
                'policeNumber attendu dans le payload : ' + mock.lastBody
            );
        }
    }

    @IsTest
    static void autoMissionnement_sante_st_alias_resolves_mapping() {
        MockHttp200 mock = new MockHttp200();
        Test.setMock(HttpCalloutMock.class, mock);

        System.runAs(adminUser()) {
            Mission__c m = new Mission__c(
                Name = 'Test ST alias',
                RecordTypeId = medecinRecordTypeId(),
                Type_Prestataire__c = 'Medecin',
                Type_de_mission__c = 'Auto-missionnement',
                Branche__c = 'ST',
                Nature_Mission__c = 'VSG',
                Nombre_dossiers__c = 1
            );

            Test.startTest();
            insert m;
            Test.stopTest();

            m = [SELECT Statut_API__c, Numero_mission2__c FROM Mission__c WHERE Id = :m.Id];
            System.assertEquals('SUCCESS', m.Statut_API__c, 'ST doit résoudre le mapping Santé/VSG');
            System.assertEquals('202605180021', m.Numero_mission2__c);
            System.assert(mock.lastBody != null, 'Appel API attendu pour branche ST');
        }
    }

    @IsTest
    static void autoMissionnement_sante_omits_police_when_blank() {
        MockHttp200 mock = new MockHttp200();
        Test.setMock(HttpCalloutMock.class, mock);

        System.runAs(adminUser()) {
            Mission__c m = new Mission__c(
                Name = 'Test police défaut',
                RecordTypeId = medecinRecordTypeId(),
                Type_Prestataire__c = 'Medecin',
                Type_de_mission__c = 'Auto-missionnement',
                Branche__c = 'ST',
                Nature_Mission__c = 'VSG',
                Nombre_dossiers__c = 1
            );

            Test.startTest();
            insert m;
            Test.stopTest();

            System.assert(
                mock.lastBody != null && !mock.lastBody.contains('policeNumber'),
                'policeNumber non envoyé sans saisie : ' + mock.lastBody
            );
        }
    }

    @IsTest
    static void autoMissionnement_sante_vacation_siege_syncs_via_queueable() {
        Test.setMock(HttpCalloutMock.class, new MockHttp200());

        System.runAs(adminUser()) {
            Mission__c m = new Mission__c(
                Name = 'Test sync santé',
                RecordTypeId = medecinRecordTypeId(),
                Type_Prestataire__c = 'Medecin',
                Type_de_mission__c = 'Auto-missionnement',
                Branche__c = 'ST',
                Nature_Mission__c = 'VSG',
                Nombre_dossiers__c = 5,
                Heure_debut_passage__c = Time.newInstance(9, 0, 0, 0),
                Heure_fin_passage__c = Time.newInstance(11, 0, 0, 0)
            );

            Test.startTest();
            insert m;
            Test.stopTest();

            Mission__c r = [
                SELECT Statut_API__c, Numero_mission2__c
                FROM Mission__c
                WHERE Id = :m.Id
            ];
            System.assertEquals('SUCCESS', r.Statut_API__c, 'Statut sync gestionnaire');
            System.assertEquals('202605180021', r.Numero_mission2__c);
        }
    }

    @IsTest
    static void autoMissionnement_at_sends_medical_control_nature() {
        MockHttp200 mock = new MockHttp200();
        Test.setMock(HttpCalloutMock.class, mock);

        System.runAs(adminUser()) {
            Mission__c m = new Mission__c(
                Name = 'Test nature AT',
                RecordTypeId = medecinRecordTypeId(),
                Type_Prestataire__c = 'Medecin',
                Type_de_mission__c = 'Auto-missionnement',
                Branche__c = 'AT',
                Nature_Mission__c = 'CM',
                Numero_police__c = '2052026000002',
                Date_survenance__c = Date.today(),
                Date_nomination__c = Date.today()
            );

            Test.startTest();
            insert m;
            Test.stopTest();

            System.assert(
                mock.lastBody != null && mock.lastBody.contains('MEDICAL_CONTROL'),
                'nature enum API : ' + mock.lastBody
            );
            System.assert(
                !mock.lastBody.contains('missionType'),
                'missionType ne doit pas être envoyé : ' + mock.lastBody
            );
        }
    }

    @IsTest
    static void autoMissionnement_at_controle_medicale_syncs() {
        MockHttp200 mock = new MockHttp200();
        Test.setMock(HttpCalloutMock.class, mock);

        System.runAs(adminUser()) {
            Mission__c m = new Mission__c(
                Name = 'Test sync AT',
                RecordTypeId = medecinRecordTypeId(),
                Type_Prestataire__c = 'Medecin',
                Type_de_mission__c = 'Auto-missionnement',
                Branche__c = 'AT',
                Nature_Mission__c = 'CM',
                Type_Sinistre__c = 'MP',
                Numero_police__c = '2052026000002',
                Date_survenance__c = Date.newInstance(2024, 5, 1),
                Date_nomination__c = Date.newInstance(2024, 5, 10),
                Reference_dossier_prestataire__c = 'REF-MED-961',
                Personnes_impliquees__c = '{"v":2,"assures":[{"personType":"Victime","civilite":"M.","nom":"Alami","prenom":"Said","dateNaissance":"1988-01-01","etatSante":"Non blessé"}]}'
            );

            Test.startTest();
            insert m;
            Test.stopTest();

            Mission__c r = [
                SELECT Statut_API__c, Numero_mission2__c, Personnes_impliquees__c
                FROM Mission__c
                WHERE Id = :m.Id
            ];
            System.assertEquals('SUCCESS', r.Statut_API__c, 'Statut sync AT');
            System.assertEquals('202605180021', r.Numero_mission2__c);
            System.assertEquals(String.valueOf(m.Id), r.Personnes_impliquees__c, 'idSalesforce persisté');
            System.assert(mock.lastBody.contains('idSalesforce'), mock.lastBody);
        }
    }

    @IsTest
    static void autoMissionnement_at_maps_person_types() {
        MockHttp200 mock = new MockHttp200();
        Test.setMock(HttpCalloutMock.class, mock);

        System.runAs(adminUser()) {
            Mission__c m = new Mission__c(
                Name = 'Test person types AT',
                RecordTypeId = medecinRecordTypeId(),
                Type_Prestataire__c = 'Medecin',
                Type_de_mission__c = 'Auto-missionnement',
                Branche__c = 'AT',
                Nature_Mission__c = 'CM',
                Numero_police__c = '2052026000002',
                Date_survenance__c = Date.today(),
                Date_nomination__c = Date.today(),
                Personnes_impliquees__c = 'Tiers|M.|Dupont|Paul||\nTémoin|Mme|Martin|Julie||'
            );

            Test.startTest();
            insert m;
            Test.stopTest();

            System.assert(mock.lastBody != null && mock.lastBody.contains('THIRD_PARTY'), mock.lastBody);
            System.assert(mock.lastBody.contains('WITNESS'), mock.lastBody);
            System.assert(mock.lastBody.contains('idSalesforce'), mock.lastBody);
        }
    }

    @IsTest
    static void non_auto_missionnement_does_not_sync() {
        Test.setMock(HttpCalloutMock.class, new MockHttp200());

        System.runAs(adminUser()) {
            Mission__c m = new Mission__c(
                Name = 'Pas auto',
                RecordTypeId = medecinRecordTypeId(),
                Type_Prestataire__c = 'Medecin',
                Type_de_mission__c = 'Missionnement',
                Branche__c = 'ST',
                Nature_Mission__c = 'VSG'
            );

            Test.startTest();
            insert m;
            Test.stopTest();

            Mission__c r = [SELECT Statut_API__c FROM Mission__c WHERE Id = :m.Id];
            System.assertEquals(null, r.Statut_API__c);
        }
    }
}
