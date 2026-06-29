/**
 * @class       AM_MissionSelector
 * @description Selector centralisant tous les SOQL relatifs à Mission__c
 *              et aux entités associées nécessaires à la création de mission.
 *
 * @pattern     Selector Pattern — SOQL isolé, WITH SECURITY_ENFORCED.
 * @layer       Données (accès en lecture uniquement — insert dans le Service)
 * @prefix      AM_ (Assurance Missions)
 *
 * @author      MissionLife360
 * @version     2.0
 * @date        2025
 */
public with sharing class AM_MissionSelector {

    // ─── Mission__c ───────────────────────────────────────────────────────────

    /**
     * Recherche une mission par son numéro AutoNumber.
     * Utilisée par MissionDomain pour résoudre la mission mère.
     *
     * @param  numeroMission  Numéro de mission (ex : 'MSN-2025-00042')
     * @return                Mission__c ou null si introuvable
     */
    public static Mission__c findByNumero(String numeroMission) {
        List<Mission__c> results = [
            SELECT Id, Name, Numero_mission__c, Statut__c,
                   Branche__c, Nature_Mission__c
            FROM   Mission__c
            WHERE  Numero_mission__c = :numeroMission
            WITH   SECURITY_ENFORCED
            LIMIT  1
        ];
        return results.isEmpty() ? null : results[0];
    }

    // ─── Account (Prestataire) ────────────────────────────────────────────────

    /**
     * Vérifie l'existence d'un compte prestataire par son Id Salesforce.
     *
     * @param  prestataireId  Id Salesforce de l'Account prestataire
     * @return                Account ou null si introuvable
     */
    public static Account findPrestataireById(Id prestataireId) {
        List<Account> results = [
            SELECT Id, Name, RecordType.DeveloperName
            FROM   Account
            WHERE  Id = :prestataireId
            WITH   SECURITY_ENFORCED
            LIMIT  1
        ];
        return results.isEmpty() ? null : results[0];
    }

    /**
     * Recherche un compte prestataire par son nom.
     *
     * @param  nomPrestataire  Nom du prestataire
     * @return                 Account ou null si introuvable
     */
    public static Account findPrestataireByNom(String nomPrestataire) {
        List<Account> results = [
            SELECT Id, Name, RecordType.DeveloperName
            FROM   Account
            WHERE  Name = :nomPrestataire
            WITH   SECURITY_ENFORCED
            LIMIT  1
        ];
        return results.isEmpty() ? null : results[0];
    }
}