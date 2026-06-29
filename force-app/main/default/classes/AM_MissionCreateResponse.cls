/**
 * @class       AM_MissionCreateResponse
 * @description DTO de réponse unique retourné par AM_WS001_MissionV2 après
 *              la tentative de création de mission via le Composite Strategy.
 *
 *              Retourne sfId + numeroMission + statut en succès,
 *              ou errorCode + messageErreur en échec.
 *
 * @pattern     Value Object / DTO — aucune logique, sérialisable JSON.
 * @layer       Interface (Couche 2 du design pattern v2)
 * @prefix      AM_ (Assurance Missions)
 *
 * @author      MissionLife360
 * @version     2.0
 * @date        2025
 */
public class AM_MissionCreateResponse {

    /** true = mission créée | false = échec */
    @AuraEnabled public Boolean  succes;

    /** Id Salesforce Mission__c (si succes = true) */
    @AuraEnabled public String   sfId;

    /** Numéro AutoNumber MSN-{YYYY}-{00000} (si succes = true) */
    @AuraEnabled public String   numeroMission;

    /** Statut initial de la mission = 'Initiée' (si succes = true) */
    @AuraEnabled public String   statut;

    /** Code erreur machine-readable (si succes = false) */
    @AuraEnabled public String   errorCode;

    /** Message d'erreur fonctionnel lisible (si succes = false) */
    @AuraEnabled public String   messageErreur;

    // ── Constructeur par défaut ────────────────────────────────────────────
    public AM_MissionCreateResponse() {}

    /**
     * Constructeur succès.
     * @param sfId          Id Salesforce de la mission créée
     * @param numeroMission Numéro AutoNumber retourné par SF
     * @param statut        Statut de la mission créée
     */
    public AM_MissionCreateResponse(String sfId, String numeroMission, String statut) {
        this.succes        = true;
        this.sfId          = sfId;
        this.numeroMission = numeroMission;
        this.statut        = statut;
        this.errorCode     = null;
        this.messageErreur = null;
    }

    /**
     * Constructeur erreur métier (AM_MissionException).
     * @param ex  Exception métier avec message + errorCode
     */
    public AM_MissionCreateResponse(AM_MissionException ex) {
        this.succes        = false;
        this.errorCode     = ex.errorCode;
        this.messageErreur = ex.getMessage();
        this.sfId          = null;
        this.numeroMission = null;
        this.statut        = null;
    }

    /**
     * Constructeur erreur générique.
     * @param errorCode    Code technique
     * @param message      Message lisible
     */
    public AM_MissionCreateResponse(String errorCode, String message) {
        this.succes        = false;
        this.errorCode     = errorCode;
        this.messageErreur = message;
        this.sfId          = null;
        this.numeroMission = null;
        this.statut        = null;
    }
}