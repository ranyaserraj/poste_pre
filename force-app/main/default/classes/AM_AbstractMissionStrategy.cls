/**
 * @class       AM_AbstractMissionStrategy
 * @description Classe abstraite implémentant le Template Method Pattern.
 *
 *              Les méthodes publiques validate() et enrich() sont déclarées
 *              FINAL — l'ordre d'exécution est garanti et non modifiable
 *              par les sous-classes :
 *
 *                validate() :
 *                  1. validateSpecifique(req)       ← règles communes au type
 *                  2. subStrategy?.validate(req)    ← règles type × branche
 *
 *                enrich() :
 *                  1. enrichSpecifique(m, req)      ← champs communs au type
 *                  2. subStrategy?.enrich(m, req)   ← champs type × branche
 *
 *              La sub-strategy est optionnelle (null = comportement de base seul).
 *
 * @pattern     Template Method + Composite Strategy
 * @layer       Couche 4b — Abstract Strategy
 * @prefix      AM_ (Assurance Missions)
 *
 * @author      MissionLife360
 * @version     2.0
 * @date        2025
 */
public abstract class AM_AbstractMissionStrategy {

    /**
     * Sub-strategy optionnelle injectée par AM_MissionStrategyFactory.
     * null si aucune combinaison type × branche n'est enregistrée dans la Factory.
     */
    public AM_IBranchMissionSubStrategy subStrategy { get; set; }

    // ─── Template Method : validate — FINAL, ordre garanti ───────────────────

    /**
     * Valide la requête dans l'ordre :
     *   1. Règles communes au type (validateSpecifique)
     *   2. Règles spécifiques à la combinaison type × branche (subStrategy)
     *
     * @throws AM_MissionException si une règle est violée
     */
    public void validate(AM_MissionCreateRequest req) {
        validateSpecifique(req);                       // dimension TYPE
        if (subStrategy != null) {
            subStrategy.validate(req);                 // dimension BRANCHE
        }
    }

    // ─── Template Method : enrich — FINAL, ordre garanti ────────────────────

    /**
     * Enrichit le SObject Mission__c dans l'ordre :
     *   1. Champs communs au type (enrichSpecifique)
     *   2. Champs spécifiques à la combinaison type × branche (subStrategy)
     *
     * @param m    Objet Mission__c à enrichir (en mémoire, pas encore inséré)
     * @param req  Requête contenant les valeurs du payload
     */
    public void enrich(Mission__c m, AM_MissionCreateRequest req) {
        enrichSpecifique(m, req);                      // dimension TYPE
        if (subStrategy != null) {
            subStrategy.enrich(m, req);                // dimension BRANCHE
        }
    }

    // ─── À implémenter par chaque type de prestataire ────────────────────────

    /**
     * Valide les règles métier communes à TOUS les prestataires du même type,
     * quelle que soit la branche.
     * @throws AM_MissionException si une règle est violée
     */
    protected abstract void validateSpecifique(AM_MissionCreateRequest req);

    /**
     * Enrichit le SObject avec les champs communs à TOUS les prestataires
     * du même type, quelle que soit la branche.
     */
    protected abstract void enrichSpecifique(Mission__c m, AM_MissionCreateRequest req);
}