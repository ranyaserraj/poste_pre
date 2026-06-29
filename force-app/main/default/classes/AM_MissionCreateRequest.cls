/**
 * @class       AM_MissionCreateRequest
 * @description Contrat d'entrée unique pour la création de mission via le pattern
 *              Composite Strategy. Contient les champs transverses (communs à tous
 *              les types et branches) ainsi que les champs optionnels spécifiques
 *              à chaque combinaison type × branche.
 *
 * @pattern     Value Object / DTO — aucune logique, sérialisable JSON.
 * @layer       Interface (Couche 2 du design pattern v2)
 * @prefix      AM_ (Assurance Missions)
 * @author      MissionLife360
 * @version     2.1
 * @date        2025
 */
public class AM_MissionCreateRequest {

    // ═══════════════════════════════════════════════════════════════════════
    // CHAMPS TRANSVERSES — lus par MissionDomain.enrichCommun()
    // ═══════════════════════════════════════════════════════════════════════

    /** Type de prestataire. Valeurs : 'Avocat' | 'Médecin' | 'Expert RD' */
    @AuraEnabled public String typePrestataire;

    /** Id Salesforce du compte prestataire (Account.Id) */
    @AuraEnabled public String prestataireId;

    /** Branche de mission. Valeurs : 'AT' | 'Autocorporel' | 'RD' | 'Santé' */
    @AuraEnabled public String brancheMission;

    /** Nature de mission (picklist dépendante de brancheMission) */
    @AuraEnabled public String natureMission;

    /** Numéro de police / référence d'adhésion */
    @AuraEnabled public String numeroPolice;

    /** Code intermédiaire */
    @AuraEnabled public String codeIntermediaire;

    /** Numéro de sinistre */
    @AuraEnabled public String numSinistre;

    /** Code produit */
    @AuraEnabled public String codeProduit;

    /** Date de création de mission (ISO 8601 : yyyy-MM-dd) */
    @AuraEnabled public String dateCreationMission;

    /** Date de nomination du prestataire (ISO 8601 : yyyy-MM-dd) */
    @AuraEnabled public String dateNomination;

    /** Date de survenance / sinistre (ISO 8601 : yyyy-MM-dd) */
    @AuraEnabled public String dateSurvenance;

    /** Sinistre non encore ouvert dans le SI (true = ouverture anticipée) */
    @AuraEnabled public Boolean sinistreNonOuvert;

    /** Numéro de mission initiale (mission mère) */
    @AuraEnabled public String numMissionInitiale;
    
    /** Numéro mission côté gestionnaire — stocké dans Numero_mission2__c */
@AuraEnabled public String numeroMission;

    /** Liste des documents associés à la mission */
    @AuraEnabled public List<AM_DocumentRef> listeDocuments;

    // ═══════════════════════════════════════════════════════════════════════
    // CHAMPS JUDICIAIRES — Avocat (RD, AT, Autocorporel)
    // lus par AM_AvocatMissionStrategy.enrichSpecifique()
    // ═══════════════════════════════════════════════════════════════════════

    /**
     * Numéro de dossier tribunal
     * Format : AAAA/ORDRE/CHAMBRE (ex : 2024/1234/13)
     */
    @AuraEnabled public String numeroDossierTribunal;

    /**
     * Degré de tribunal / phase judiciaire.
     * Valeurs API : 'PREMIERE_INSTANCE' | 'APPEL' | 'CASSATION'
     */
    @AuraEnabled public String tribunalPhase;

    /**
     * Juridiction (valeur picklist SF).
     * Ex : '114' (valeur API du champ Juridiction__c)
     */
    @AuraEnabled public String juridiction;

    /**
     * Nature du dossier.
     * Valeurs API : 'CIVIL' | 'PENAL' | 'SOCIAL' | 'COMMERCIAL'
     */
    @AuraEnabled public String natureDossier;

    /** Référence dossier prestataire / avocat */
    @AuraEnabled public String providerFileNumber;

    /** Année du dossier (ex : '2024') */
    @AuraEnabled public String anneeDossier;

    /** Numéro d'ordre du dossier (ex : '1234') */
    @AuraEnabled public String numOrdre;

    /** Numéro de chambre (ex : '13') */
    @AuraEnabled public String numChambre;

    // ═══════════════════════════════════════════════════════════════════════
    // CHAMPS SPÉCIFIQUES TYPE — lus par strategy.enrichSpecifique()
    // ═══════════════════════════════════════════════════════════════════════

    // ── Médecin ────────────────────────────────────────────────────────────
    /** Spécialité médicale (Médecin) */
    @AuraEnabled public String specialiteMedecin;

    // ── Expert RD ──────────────────────────────────────────────────────────
    /** Type d'évaluation Dintilhac (Expert RD) */
    @AuraEnabled public String typeEvaluation;

    // ═══════════════════════════════════════════════════════════════════════
    // CHAMPS SPÉCIFIQUES BRANCHE — lus par subStrategy.enrich()
    // ═══════════════════════════════════════════════════════════════════════

    // ── AT (Accident de Travail) ───────────────────────────────────────────
    /** Date de l'accident de travail (ISO 8601 : yyyy-MM-dd) */
    @AuraEnabled public String dateAccident;

    /**
     * Nature de l'accident.
     * Valeurs : 'Accident sur lieu de travail' | 'Accident de trajet'
     *           | 'Maladie professionnelle'
     */
    @AuraEnabled public String natureAccidentTravail;

    /** Taux d'incapacité permanente partielle IPP (0–100) */
    @AuraEnabled public Decimal tauxIPP;

    /** Date de fixation de l'IPP (ISO 8601 : yyyy-MM-dd) */
    @AuraEnabled public String dateIPP;

    /** Rente AT annuelle (montant Decimal) */
    @AuraEnabled public Decimal renteAT;

    /** Date de consolidation médicale (ISO 8601 : yyyy-MM-dd) */
    @AuraEnabled public String dateConsolidation;

    /** RQTH — Reconnaissance Qualité de Travailleur Handicapé */
    @AuraEnabled public Boolean rqth;

    /** Taux d'incapacité IP retenu (Avocat AT, 0–100) */
    @AuraEnabled public Decimal tauxIncapacite;

    // ── RC (Responsabilité Civile) ─────────────────────────────────────────
    /** Provision estimée (Avocat RC) */
    @AuraEnabled public Decimal provisionEstimee;

    /** Type de plaidoirie (Avocat RC) */
    @AuraEnabled public String typePlaidoirie;

    /** Déficit fonctionnel (Médecin RC) */
    @AuraEnabled public Decimal deficitFonctionnel;

    /** Perte de gains professionnels (Médecin RC) */
    @AuraEnabled public Decimal perteGains;

    // ── Auto / Autocorporel ────────────────────────────────────────────────
    /** Référence sinistre auto (Avocat Auto) */
    @AuraEnabled public String refSinistreAuto;

    /** Recours tiers (Avocat Auto) */
    @AuraEnabled public Boolean recoursTiers;

    // ── RD AT ──────────────────────────────────────────────────────────────
    /** Capital représentatif (Expert RD AT) */
    @AuraEnabled public Decimal capitalRepresentatif;

    // ── Inner class : référence document ───────────────────────────────────
    public class AM_DocumentRef {
        @AuraEnabled public String idDocument;
        @AuraEnabled public String typologieDocument;
    }
}