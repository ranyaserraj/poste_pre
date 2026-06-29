/**
 * @class       AM_MedecinSanteSubStrategy
 * @description Sub-strategy pour la combinaison Médecin × Santé.
 *
 * @pattern     Strategy (sub) — implémente AM_IBranchMissionSubStrategy
 * @layer       Couche 4c — Sub-Strategy
 * @prefix      AM_ (Assurance Missions)
 * @author      MissionLife360
 * @version     1.0
 * @date        2025
 */
public with sharing class AM_MedecinSanteSubStrategy
        implements AM_IBranchMissionSubStrategy {

    public void validate(AM_MissionCreateRequest req) {
        if (String.isBlank(req.numSinistre) && req.sinistreNonOuvert != true) {
            throw new AM_MissionException(
                'Le numéro de sinistre est obligatoire pour Médecin Santé (ou sinistreNonOuvert = true).',
                'NUM_SINISTRE_REQUIS'
            );
        }
    }

    public void enrich(Mission__c m, AM_MissionCreateRequest req) {
        // Santé : spécialité médicale éventuelle déjà posée par enrichSpecifique du Médecin
    }
}