@IsTest
private class MissionGestReferentialTest {

    private class PoliceValidateMock implements HttpCalloutMock {
        public HTTPResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            if (req.getEndpoint().contains('polices/validate')) {
                res.setBody(
                    '{"valid":true,"message":"OK","policeId":42,"numeroPolice":"POL-AT-001"}'
                );
            } else if (req.getEndpoint().contains('sinistres/police')) {
                res.setBody('[{"numeroSinistre":"SIN-001","policeId":42}]');
            } else {
                res.setBody('[]');
            }
            return res;
        }
    }

    @IsTest
    static void validateBeforeSync_ok_when_police_and_sinistre_valid() {
        Test.setMock(HttpCalloutMock.class, new PoliceValidateMock());
        Mission__c m = new Mission__c(
            Branche__c = 'AT',
            Numero_police__c = 'POL-AT-001',
            Numero_sinistre__c = 'SIN-001',
            Date_survenance__c = Date.today()
        );
        System.assertEquals(null, MissionGestionnaireReferentialService.validateBeforeSync(m, null));
    }

    @IsTest
    static void validateBeforeSync_skips_when_police_api_disabled() {
        Mission__c m = new Mission__c(
            Branche__c = 'AT',
            Numero_police__c = 'POL-AT-001',
            Numero_sinistre__c = '567',
            Date_survenance__c = Date.today()
        );
        System.assertEquals(null, MissionGestionnaireReferentialService.validateBeforeSync(m, null));
    }
}
