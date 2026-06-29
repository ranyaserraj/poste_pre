public with sharing class PrestataireHomeController {

    private static Id getAccountIdCurrentUser() {
        User u = [
            SELECT Contact.AccountId
            FROM   User
            WHERE  Id = :UserInfo.getUserId()
            LIMIT  1
        ];
        return (u.Contact != null) ? u.Contact.AccountId : null;
    }

    @AuraEnabled(cacheable=true)
    public static String getPrenomPrestataire() {
        try {
            User u = [
                SELECT FirstName, Contact.Account.Name
                FROM   User
                WHERE  Id = :UserInfo.getUserId()
                LIMIT  1
            ];
            String prenom = u.FirstName;
            if (String.isBlank(prenom) && u.Contact != null) {
                prenom = u.Contact.Account.Name;
            }
            return String.isBlank(prenom) ? 'Prestataire' : prenom;
        } catch (Exception e) {
            return 'Prestataire';
        }
    }

    @AuraEnabled(cacheable=true)
    public static HomeStatsWrapper getHomeStats() {
        try {
            Id accountId = getAccountIdCurrentUser();
            if (accountId == null) return new HomeStatsWrapper();

            HomeStatsWrapper result = new HomeStatsWrapper();

            result.missionsActives = [
                SELECT COUNT()
                FROM   Mission__c
                WHERE  Prestataire__c = :accountId
                AND    Statut__c IN ('Initiee', 'En_cours', 'Rapport_attendu')
            ];

            result.missionsCloturees = [
                SELECT COUNT()
                FROM   Mission__c
                WHERE  Prestataire__c = :accountId
                AND    Statut__c IN ('Cloturee', 'Rapport_recu')
            ];

            Date debutMois = Date.today().toStartOfMonth();
            result.nouvellesCeMois = [
                SELECT COUNT()
                FROM   Mission__c
                WHERE  Prestataire__c = :accountId
                AND    Date_nomination__c >= :debutMois
            ];

            AggregateResult[] aggMsg = [
                SELECT SUM(Echanges_non_lus__c) total
                FROM   Mission__c
                WHERE  Prestataire__c = :accountId
                AND    Statut__c NOT IN ('Cloturee', 'Annulee')
            ];
            if (!aggMsg.isEmpty() && aggMsg[0].get('total') != null) {
                result.messagesNonLus = ((Decimal) aggMsg[0].get('total')).intValue();
            }

            return result;

        } catch (Exception e) {
            System.debug('Erreur getHomeStats: ' + e.getMessage());
            return new HomeStatsWrapper();
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<ActiviteWrapper> getActivitesRecentes() {
        try {
            Id accountId = getAccountIdCurrentUser();
            if (accountId == null) return new List<ActiviteWrapper>();

            List<Mission__c> missions = [
                SELECT Id, Numero_mission__c, Statut__c, Branche__c,
                       Date_nomination__c, LastModifiedDate
                FROM   Mission__c
                WHERE  Prestataire__c = :accountId
                ORDER BY LastModifiedDate DESC
                LIMIT  5
            ];

            List<ActiviteWrapper> result = new List<ActiviteWrapper>();
            for (Mission__c m : missions) {
                ActiviteWrapper aw = new ActiviteWrapper();
                aw.id        = m.Id;
                aw.reference = m.Numero_mission__c;
                aw.statut    = m.Statut__c;
                aw.dateModif = m.LastModifiedDate != null
                    ? m.LastModifiedDate.format('yyyy-MM-dd\'T\'HH:mm:ss\'Z\'')
                    : null;
                aw.libelle   = buildLibelle(m.Statut__c);
                result.add(aw);
            }
            return result;

        } catch (Exception e) {
            System.debug('Erreur getActivitesRecentes: ' + e.getMessage());
            return new List<ActiviteWrapper>();
        }
    }

    private static String buildLibelle(String statut) {
        Map<String, String> labels = new Map<String, String>{
            'Initiee'         => 'Nouvelle mission assignée',
            'En_cours'        => 'Mission en cours',
            'Rapport_attendu' => 'Rapport attendu',
            'Rapport_recu'    => 'Rapport reçu',
            'Cloturee'        => 'Mission clôturée',
            'Annulee'         => 'Mission annulée'
        };
        return labels.containsKey(statut) ? labels.get(statut) : 'Mission mise à jour';
    }

    public class HomeStatsWrapper {
        @AuraEnabled public Integer missionsActives   = 0;
        @AuraEnabled public Integer missionsCloturees = 0;
        @AuraEnabled public Integer nouvellesCeMois   = 0;
        @AuraEnabled public Integer messagesNonLus    = 0;
    }

    public class ActiviteWrapper {
        @AuraEnabled public Id     id;
        @AuraEnabled public String reference;
        @AuraEnabled public String statut;
        @AuraEnabled public String libelle;
        @AuraEnabled public String dateModif;
    }
}