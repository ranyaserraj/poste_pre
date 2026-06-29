public with sharing class ExpertRdKpiController {

    public class KpiResult {
        @AuraEnabled public Integer missionsInitiees       = 0;
        @AuraEnabled public Integer missionsPrisesEnCharge = 0;
        @AuraEnabled public Integer expertisesEnCours      = 0;
        @AuraEnabled public Integer rapportsEnvoyes        = 0;
        @AuraEnabled public Integer rapportsValides        = 0;
        @AuraEnabled public Integer missionsRejetees       = 0;
        @AuraEnabled public Integer missionsCloturees      = 0;
    }

    @AuraEnabled(cacheable=true)
    public static KpiResult getExpertRdKpis() {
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

            // -- Missions groupees par Statut__c --
            for (AggregateResult ar : [
                SELECT Statut__c st, COUNT(Id) cnt
                FROM   Mission__c
                WHERE  Prestataire__c = :accountId
                GROUP BY Statut__c
            ]) {
                String  statut = (String)  ar.get('st');
                Integer cnt    = (Integer) ar.get('cnt');

                if      (statut == 'Initiée')           res.missionsInitiees       = cnt;
                else if (statut == 'Prise en charge')   res.missionsPrisesEnCharge = cnt;
                else if (statut == 'En cours')          res.expertisesEnCours      = cnt;
                else if (statut == 'Rapport valide')    res.rapportsValides        = cnt;
                else if (statut == 'Rejetée')           res.missionsRejetees       = cnt;
                else if (statut == 'Cloturée')          res.missionsCloturees      = cnt;
            }

            // -- Rapports envoyes : Document__c deposes dans Alfresco --
            // GED_Id__c     = alfrescoId (ex: workspace://SpacesStore/<nodeRef>)
            // GED_System__c = Alfresco   (discriminant si multi-GED)
            List<AggregateResult> rapports = [
                SELECT COUNT(Id) cnt
                FROM   Document__c
                WHERE  Mission__r.Prestataire__c = :accountId
                AND    Type_document__c          = 'Rapport evaluation RD'
                AND    GED_Id__c                 != null
            ];
            res.rapportsEnvoyes = rapports.isEmpty()
                ? 0
                : (Integer) rapports[0].get('cnt');

            return res;

        } catch (Exception e) {
            System.debug('Erreur getExpertRdKpis: ' + e.getMessage());
            return res;
        }
    }

    @AuraEnabled(cacheable=true)
    public static String getPrestataireType() {
        try {
            User currentUser = [
                SELECT Contact.Account.RecordType.DeveloperName
                FROM   User
                WHERE  Id = :UserInfo.getUserId()
                LIMIT  1
            ];

            if (currentUser.Contact == null || currentUser.Contact.Account == null) {
                return null;
            }

            return currentUser.Contact.Account.RecordType.DeveloperName;

        } catch (Exception e) {
            System.debug('Erreur getPrestataireType: ' + e.getMessage());
            return null;
        }
    }
}