public with sharing class AvocatKpiController {

    public class KpiResult {
        @AuraEnabled public Integer missionsInitiees     = 0;
        @AuraEnabled public Integer missionsPrisesEnCharge = 0;
        @AuraEnabled public Integer missionsEnCours     = 0;
        @AuraEnabled public Integer missionsRejetees    = 0;
        @AuraEnabled public Integer missionsCloturees   = 0;

        @AuraEnabled public Integer phasesPremiereInstance = 0;
        @AuraEnabled public Integer phasesCourAppel        = 0;
        @AuraEnabled public Integer phasesCourCassation    = 0;
    }

    @AuraEnabled(cacheable=true)
    public static KpiResult getAvocatKpis() {
        KpiResult res = new KpiResult();

        try {
            User currentUser = [
                SELECT Contact.AccountId
                FROM User
                WHERE Id = :UserInfo.getUserId()
                LIMIT 1
            ];

            if (currentUser.Contact == null || currentUser.Contact.AccountId == null) {
                return res;
            }

            Id accountId = currentUser.Contact.AccountId;

            // ── Missions mères (ParentId__c = null) groupées par Statut__c ──
            for (AggregateResult ar : [
                SELECT Statut__c st, COUNT(Id) cnt
                FROM Mission__c
                WHERE Prestataire__c = :accountId
                AND ParentId__c = null
                GROUP BY Statut__c
            ]) {
                String statut = (String) ar.get('st');
                Integer cnt   = (Integer) ar.get('cnt');

                if (statut == 'Initiée')           res.missionsInitiees      = cnt;
                else if (statut == 'Prise en charge') res.missionsPrisesEnCharge = cnt;
                else if (statut == 'En cours de traitement') res.missionsEnCours = cnt;
                else if (statut == 'Rejetée')      res.missionsRejetees      = cnt;
                else if (statut == 'Cloturee')     res.missionsCloturees     = cnt;
            }

            // ── Phases (ParentId__c != null) groupées par Degre_de_tribunal__c ──
            for (AggregateResult ar : [
                SELECT Degre_de_tribunal__c deg, COUNT(Id) cnt
                FROM Mission__c
                WHERE Prestataire__c = :accountId
                AND ParentId__c != null
                GROUP BY Degre_de_tribunal__c
            ]) {
                String degre = (String) ar.get('deg');
                Integer cnt  = (Integer) ar.get('cnt');

                if (degre == '1ère instance')      res.phasesPremiereInstance = cnt;
                else if (degre == 'Cour d\'appel')  res.phasesCourAppel        = cnt;
                else if (degre == 'Cour de cassation') res.phasesCourCassation = cnt;
            }

            return res;

        } catch (Exception e) {
            System.debug('❌ Erreur getAvocatKpis: ' + e.getMessage());
            return res;
        }
    }
    @AuraEnabled(cacheable=true)
    public static String getPrestataireType() {
        try {
            User currentUser = [
                SELECT Account.RecordType.DeveloperName,
                       Contact.Account.RecordType.DeveloperName
                FROM User
                WHERE Id = :UserInfo.getUserId()
                LIMIT 1
            ];

            if (currentUser.Account != null
                && String.isNotBlank(currentUser.Account.RecordType.DeveloperName)) {
                return currentUser.Account.RecordType.DeveloperName;
            }

            if (currentUser.Contact != null
                && currentUser.Contact.Account != null
                && String.isNotBlank(currentUser.Contact.Account.RecordType.DeveloperName)) {
                return currentUser.Contact.Account.RecordType.DeveloperName;
            }

            return null;

        } catch (Exception e) {
            System.debug('❌ Erreur getPrestataireType: ' + e.getMessage());
            return null;
        }
    }
}