@IsTest
private class MissionPhaseMessageControllerTest {

    private class PhaseMessagesMock implements HttpCalloutMock {
        public String lastPath;

        public HTTPResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            lastPath = req.getEndpoint();
            if (req.getMethod() == 'GET') {
                res.setBody(
                    '[{"id":1,"content":"Bonjour GS","senderName":"GS","senderRole":"GESTIONNAIRE","sentAt":"2026-05-18T10:00:00Z","tag":"INFORMATION","isRead":false}]'
                );
            } else if (req.getMethod() == 'POST') {
                res.setBody(
                    '{"id":2,"content":"Réponse phase","senderName":"Prestataire","senderRole":"PRESTATAIRE","sentAt":"2026-05-18T11:00:00Z","tag":"QUESTION_TECHNIQUE","isRead":false}'
                );
            }
            return res;
        }
    }

    @IsTest
    static void getMessagingGate_withoutPhaseId_disabled() {
        Account acc = new Account(Name = 'Test Avocat');
        insert acc;
        Contact con = new Contact(LastName = 'Avocat', AccountId = acc.Id);
        insert con;

        Mission__c parent = new Mission__c(
            Name = 'Mission mère',
            Prestataire__c = acc.Id,
            Type_Prestataire__c = 'Avocat'
        );
        insert parent;

        Mission__c phase = new Mission__c(
            Name = 'Phase 1',
            Prestataire__c = acc.Id,
            Type_Prestataire__c = 'Avocat',
            ParentId__c = parent.Id
        );
        insert phase;

        User u = createPortalUser(con.Id);
        System.runAs(u) {
            MissionPhaseMessageController.MessagingGateDto gate =
                MissionPhaseMessageController.getMessagingGate(phase.Id);
            System.assertEquals(false, gate.messagingEnabled);
            System.assert(
                gate.disabledMessage != null
                    && gate.disabledMessage.contains('Phase_Id'),
                'Message gate sans Phase_Id__c'
            );
        }
    }

    @IsTest
    static void getMessagingGate_withPhaseId_enabled() {
        Account acc = new Account(Name = 'Test Avocat 2');
        insert acc;
        Contact con = new Contact(LastName = 'Avocat2', AccountId = acc.Id);
        insert con;

        Mission__c parent = new Mission__c(
            Name = 'Mission mère 2',
            Prestataire__c = acc.Id,
            Type_Prestataire__c = 'Avocat'
        );
        insert parent;

        Mission__c phase = new Mission__c(
            Name = 'Phase sync',
            Prestataire__c = acc.Id,
            Type_Prestataire__c = 'Avocat',
            ParentId__c = parent.Id,
            Phase_Id__c = 88001
        );
        insert phase;

        User u = createPortalUser(con.Id);
        System.runAs(u) {
            MissionPhaseMessageController.MessagingGateDto gate =
                MissionPhaseMessageController.getMessagingGate(phase.Id);
            System.assertEquals(true, gate.messagingEnabled);
            System.assertEquals('88001', gate.phaseIdGestionnaire);
        }
    }

    @IsTest
    static void sendMessage_callsPhaseApiPath() {
        Account acc = new Account(Name = 'Test send phase');
        insert acc;
        Contact con = new Contact(LastName = 'Send', AccountId = acc.Id);
        insert con;

        Mission__c parent = new Mission__c(
            Name = 'Mère send',
            Prestataire__c = acc.Id,
            Type_Prestataire__c = 'Avocat'
        );
        insert parent;

        Mission__c phase = new Mission__c(
            Name = 'Phase send',
            Prestataire__c = acc.Id,
            Type_Prestataire__c = 'Avocat',
            ParentId__c = parent.Id,
            Phase_Id__c = 88002
        );
        insert phase;

        PhaseMessagesMock mock = new PhaseMessagesMock();
        Test.setMock(HttpCalloutMock.class, mock);

        User u = createPortalUser(con.Id);
        Test.startTest();
        System.runAs(u) {
            MissionPhaseMessageController.MessageDto sent =
                MissionPhaseMessageController.sendMessage(
                    phase.Id,
                    'Test message phase',
                    'INFORMATION'
                );
            System.assertNotEquals(null, sent);
            MissionPhaseMessageController.syncPendingOutbound(
                phase.Id,
                sent.sfExchangeId
            );
        }
        Test.stopTest();

        System.assert(
            mock.lastPath != null && mock.lastPath.contains('phases'),
            'Callout doit cibler /missions/phases/'
        );
    }

    private static User createPortalUser(Id contactId) {
        Profile p = [SELECT Id FROM Profile WHERE Name LIKE '%Customer Community%' LIMIT 1];
        User u = new User(
            Alias = 'tavoc',
            Email = 'testavoc@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'AvocatPortail',
            LanguageLocaleKey = 'fr',
            LocaleSidKey = 'fr_FR_Euro',
            ProfileId = p.Id,
            TimeZoneSidKey = 'Europe/Paris',
            Username = 'testavoc' + Crypto.getRandomInteger() + '@example.com',
            ContactId = contactId
        );
        insert u;
        return u;
    }
}
