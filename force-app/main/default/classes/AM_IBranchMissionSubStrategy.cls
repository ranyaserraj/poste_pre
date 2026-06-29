/**
 * @interface   AM_IBranchMissionSubStrategy
 * @description Contrat des sub-strategies de branche.
 *              Chaque implémentation porte les règles et les champs
 *              spécifiques à UNE combinaison type × branche.
 *
 *              Appelée APRÈS la base strategy (garantie par le Template Method).
 *              Peut compléter ou surcharger les champs posés par enrichSpecifique().
 *
 * @pattern     Strategy (branche) dans le Composite Strategy
 * @layer       Couche 4c — Sub-Strategy
 * @prefix      AM_ (Assurance Missions)
 *
 * @author      MissionLife360
 * @version     2.0
 * @date        2025
 */
public interface AM_IBranchMissionSubStrategy {

    /**
     * Valide les règles spécifiques à la combinaison type × branche.
     * @throws AM_MissionException si une règle est violée
     */
    void validate(AM_MissionCreateRequest req);

    /**
     * Enrichit le SObject avec les champs spécifiques à la combinaison type × branche.
     * @param m    SObject Mission__c déjà partiellement enrichi par enrichSpecifique()
     * @param req  Requête source
     */
    void enrich(Mission__c m, AM_MissionCreateRequest req);
}