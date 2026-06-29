@IsTest
private class MissionInboundPhaseMessageApiTest {

    private class InboundMock implements HttpCalloutMock {
        public HTTPResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(201);
            res.setBody('{"id":99,"content":"Inbound test"}');
            return res;
        }
    }

    @IsTest
    static void createMessage_restPhasePath() {
        Account acc = new Account(Name = 'Inbound phase');
        insert acc;

        Mission__c parent = new Mission__c(
            Name = 'Parent inbound',
            Prestataire__c = acc.Id,
            Type_Prestataire__c = 'Avocat'
        );
        insert parent;

        Mission__c phase = new Mission__c(
            Name = 'Phase inbound',
            Prestataire__c = acc.Id,
            Type_Prestataire__c = 'Avocat',
            ParentId__c = parent.Id,
            Phase_Id__c = 77001
        );
        insert phase;

        Test.setMock(HttpCalloutMock.class, new InboundMock());

        RestRequest req = new RestRequest();
        req.requestUri = '/services/apexrest/portail/v1/missions/phases/77001/messages';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(
            '{"content":"Hello","tag":"INFORMATION","senderName":"GS","senderRole":"GESTIONNAIRE"}'
        );
        RestContext.request = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        MissionInboundPhaseMessageApi.createMessage();
        Test.stopTest();

        System.assertEquals(201, RestContext.response.statusCode);
    }
}
