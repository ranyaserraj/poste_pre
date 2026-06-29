/**
 * @class       AM_MedecinMissionStrategy
 * @description Strategy de base pour le type Médecin.
 *              Gère les règles de validation et l'enrichissement communs
 *              à TOUS les médecins, quelle que soit la branche.
 *
 * @pattern     Template Method (étend AM_AbstractMissionStrategy)
 * @layer       Couche 4b — Strategy par type
 * @prefix      AM_ (Assurance Missions)
 *
 * @author      MissionLife360
 * @version     2.0
 * @date        2025
 */
public with sharing class AM_MedecinMissionStrategy extends AM_AbstractMissionStrategy {

    private static final Set<String> BRANCHES_OK = new Set<String>{
        'Sinistres Accident de travail', 'AT',
        'Santé'
    };

    // ─── validateSpecifique — règles communes à tous les Médecins ────────────

    protected override void validateSpecifique(AM_MissionCreateRequest req) {

        if (!BRANCHES_OK.contains(req.brancheMission)) {
            throw new AM_MissionException(
                'Branche non autorisée pour un Médecin : ' + req.brancheMission
                    + '. Valeurs acceptées : ' + String.join(new List<String>(BRANCHES_OK), ', '),
                'BRANCHE_MEDECIN_INVALIDE'
            );
        }
        if (String.isBlank(req.prestataireId)) {
            throw new AM_MissionException(
                'L\'Id du prestataire (médecin) est obligatoire.',
                'PRESTATAIRE_ID_REQUIS'
            );
        }
        if (String.isBlank(req.natureMission)) {
            throw new AM_MissionException(
                'La nature de mission est obligatoire.',
                'NATURE_MISSION_REQUISE'
            );
        }
        if (String.isBlank(req.numSinistre) && req.sinistreNonOuvert != true) {
            throw new AM_MissionException(
                'Le numéro de sinistre est obligatoire (ou sinistreNonOuvert = true).',
                'NUM_SINISTRE_REQUIS'
            );
        }
        if ('Consolidation AT'.equalsIgnoreCase(req.natureMission)
            && String.isBlank(req.numMissionInitiale)) {
            throw new AM_MissionException(
                'Le numéro de mission initiale est obligatoire pour une Consolidation AT.',
                'NUM_MISSION_INITIALE_REQUIS'
            );
        }
    }

    // ─── enrichSpecifique — champs communs à tous les Médecins ───────────────

    protected override void enrichSpecifique(Mission__c m, AM_MissionCreateRequest req) {
        m.Specialite__c      = req.specialiteMedecin;
        m.Type_de_mission__c = 'Auto-missionnement';
        // TODO: créer Convocation_A_Planifier__c (Checkbox), Delai_Rapport_Jours__c (Number) sur Mission__c
    }
}