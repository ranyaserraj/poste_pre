@IsTest
private class MissionGestionnaireAssuredServiceTest {
    private class MockAssuresGet implements HttpCalloutMock {
        public String lastEndpoint;

        public HTTPResponse respond(HttpRequest req) {
            lastEndpoint = req.getEndpoint();
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setStatus('OK');
            res.setBody(
                '[{"id":1,"civility":"M.","firstName":"Luc","lastName":"Bernard","birthDate":"1990-01-01","type":"VICTIM","idSalesforce":"a0D000000000001"}]'
            );
            return res;
        }
    }

    @IsTest
    static void getAssuresBySalesforceId_returns_list() {
        MockAssuresGet mock = new MockAssuresGet();
        Test.setMock(HttpCalloutMock.class, mock);

        List<Map<String, Object>> rows =
            MissionGestionnaireAssuredService.getAssuresBySalesforceId('a0D000000000001');

        System.assertEquals(1, rows.size());
        System.assertEquals('Bernard', rows[0].get('lastName'));
        System.assert(
            mock.lastEndpoint != null && mock.lastEndpoint.toLowerCase().contains('assures/salesforce'),
            mock.lastEndpoint
        );
    }

    @IsTest
    static void preparePersons_parses_pending_json_without_separate_post() {
        System.runAs(testUser()) {
            Mission__c m = new Mission__c(
                Name = 'Test assured pending',
                RecordTypeId = testRecordTypeId(),
                Type_Prestataire__c = 'Medecin',
                Type_de_mission__c = 'Auto-missionnement',
                Branche__c = 'AT',
                Nature_Mission__c = 'CM',
                Personnes_impliquees__c = '{"v":2,"assures":[{"personType":"Victime","civilite":"M.","nom":"Test","prenom":"User","dateNaissance":"2000-01-01"}]}'
            );
            insert m;
            m = [SELECT Id, Personnes_impliquees__c FROM Mission__c WHERE Id = :m.Id];

            MissionGestionnaireAssuredService.AssuredRegistrationResult r =
                MissionGestionnaireAssuredService.preparePersonsForAtMission(m);

            System.assertEquals(null, r.errorMessage);
            System.assertEquals(1, r.personRefsForMissionPost.size());
            System.assertEquals(String.valueOf(m.Id), r.persistedFieldValue);
            System.assert(
                JSON.serialize(r.personRefsForMissionPost).contains('Test'),
                JSON.serialize(r.personRefsForMissionPost)
            );
        }
    }

    private static User testUser() {
        List<User> users = [
            SELECT Id
            FROM User
            WHERE IsActive = TRUE
                AND (Profile.Name = 'System Administrator' OR Profile.Name = 'Administrateur système')
            LIMIT 1
        ];
        return users.isEmpty() ? new User(Id = UserInfo.getUserId()) : users[0];
    }

    private static Id testRecordTypeId() {
        for (RecordTypeInfo ri : Schema.SObjectType.Mission__c.getRecordTypeInfos()) {
            if (ri.isAvailable() && ri.getDeveloperName() == 'Medecin') {
                return ri.getRecordTypeId();
            }
        }
        return Schema.SObjectType.Mission__c.getRecordTypeInfos()[0].getRecordTypeId();
    }
}
