/**
 * @class       AM_MedecinCorpoSubStrategy
 * @description Sub-strategy pour la combinaison Médecin × Corporel et Santé.
 *
 * @pattern     Strategy (sub) — implémente AM_IBranchMissionSubStrategy
 * @layer       Couche 4c — Sub-Strategy
 * @prefix      AM_ (Assurance Missions)
 * @author      MissionLife360
 * @version     2.0
 * @date        2025
 */
public with sharing class AM_MedecinCorpoSubStrategy
        implements AM_IBranchMissionSubStrategy {

    public void validate(AM_MissionCreateRequest req) {
        // Aucune contrainte supplémentaire spécifique à Médecin Corporel et Santé
    }

    public void enrich(Mission__c m, AM_MissionCreateRequest req) {
        m.Type_de_mission__c = 'Auto-missionnement';
        // TODO: créer Convocation_A_Planifier__c (Checkbox), Delai_Rapport_Jours__c (Number) sur Mission__c
    }
}