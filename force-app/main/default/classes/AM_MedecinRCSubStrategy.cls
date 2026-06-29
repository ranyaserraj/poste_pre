/**
 * @class       AM_MedecinRCSubStrategy
 * @description Sub-strategy pour la combinaison Médecin × Responsabilité Civile.
 *
 * @pattern     Strategy (sub) — implémente AM_IBranchMissionSubStrategy
 * @layer       Couche 4c — Sub-Strategy
 * @prefix      AM_ (Assurance Missions)
 * @author      MissionLife360
 * @version     2.0
 * @date        2025
 */
public with sharing class AM_MedecinRCSubStrategy
        implements AM_IBranchMissionSubStrategy {

    public void validate(AM_MissionCreateRequest req) {
        // Aucune contrainte supplémentaire spécifique à Médecin RC
    }

    public void enrich(Mission__c m, AM_MissionCreateRequest req) {
        m.Type_de_mission__c = 'Auto-missionnement';
        // TODO: créer Deficit_Fonct__c (Number), Perte_Gains__c (Currency) sur Mission__c
    }
}