public with sharing class MedecinKpiController {

    public class KpiResult {
        @AuraEnabled public Integer missionsInitiees       = 0;
        @AuraEnabled public Integer missionsPrisesEnCharge = 0;
        @AuraEnabled public Integer missionsEnCours        = 0;
        @AuraEnabled public Integer rapportsEnvoyes        = 0;
        @AuraEnabled public Integer missionsRejetees       = 0;
        @AuraEnabled public Integer missionsCloturees      = 0;
    }

    @AuraEnabled(cacheable=true)
    public static KpiResult getMedecinKpis() {
        KpiResult res = new KpiResult();

        try {
            User currentUser = [
                SELECT Contact.AccountId
                FROM   User
                WHERE  Id = :UserInfo.getUserId()
                LIMIT  1
            ];

            if (currentUser.Contact == null || currentUser.Contact.AccountId == null) {
                return res;
            }

            Id accountId = currentUser.Contact.AccountId;
            Id missionRtId = resolveMedecinMissionRecordTypeId();

            List<AggregateResult> rows;
            if (missionRtId != null) {
                rows = [
                    SELECT Statut__c st, COUNT(Id) cnt
                    FROM   Mission__c
                    WHERE  Prestataire__c = :accountId
                    AND    RecordTypeId   = :missionRtId
                    GROUP BY Statut__c
                ];
            } else {
                rows = [
                    SELECT Statut__c st, COUNT(Id) cnt
                    FROM   Mission__c
                    WHERE  Prestataire__c = :accountId
                    GROUP BY Statut__c
                ];
            }

            for (AggregateResult ar : rows) {
                String  statut = (String)  ar.get('st');
                Integer cnt    = (Integer) ar.get('cnt');

                if      (statut == 'Initiée')                 res.missionsInitiees       = cnt;
                else if (statut == 'Prise en charge')         res.missionsPrisesEnCharge = cnt;
                else if (statut == 'En cours de traitement') res.missionsEnCours        = cnt;
                else if (statut == 'Rapport envoyé')          res.rapportsEnvoyes        = cnt;
                else if (statut == 'Rejetée')                 res.missionsRejetees       = cnt;
                else if (statut == 'Cloturee')                res.missionsCloturees      = cnt;
            }

            return res;

        } catch (Exception e) {
            System.debug('Erreur getMedecinKpis: ' + e.getMessage());
            return res;
        }
    }

    private static Id resolveMedecinMissionRecordTypeId() {
        List<RecordType> missionRts = [
            SELECT Id
            FROM   RecordType
            WHERE  SObjectType = 'Mission__c'
            AND    DeveloperName = 'Medecin'
            AND    IsActive = true
            LIMIT  1
        ];
        return missionRts.isEmpty() ? null : missionRts[0].Id;
    }
}
