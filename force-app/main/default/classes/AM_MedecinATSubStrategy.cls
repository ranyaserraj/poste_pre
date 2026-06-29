/**
 * @class       AM_MedecinATSubStrategy
 * @description Sub-strategy pour la combinaison Médecin × Sinistres AT.
 *
 * @pattern     Strategy (sub) — implémente AM_IBranchMissionSubStrategy
 * @layer       Couche 4c — Sub-Strategy
 * @prefix      AM_ (Assurance Missions)
 *
 * @see         AM_MedecinMissionStrategy
 * @see         AM_MissionStrategyFactory  clé : 'Médecin_Sinistres Accident de travail'
 *
 * @author      MissionLife360
 * @version     2.0
 * @date        2025
 */
public with sharing class AM_MedecinATSubStrategy
        implements AM_IBranchMissionSubStrategy {

    private static final Set<String> NATURES_ACCIDENT_VALIDES = new Set<String>{
        'Accident sur lieu de travail',
        'Accident de trajet',
        'Maladie professionnelle'
    };

    // ─── validate — règles Médecin × AT ──────────────────────────────────────

    public void validate(AM_MissionCreateRequest req) {

        if (!'Dépôt de chèque CDRA'.equalsIgnoreCase(req.natureMission)
            && String.isBlank(req.dateAccident)) {
            throw new AM_MissionException(
                'La date d\'accident est obligatoire pour Médecin AT.',
                'DATE_ACCIDENT_REQUISE'
            );
        }

        if (!'Dépôt de chèque CDRA'.equalsIgnoreCase(req.natureMission)) {
            if (String.isBlank(req.natureAccidentTravail)) {
                throw new AM_MissionException(
                    'La nature de l\'accident est obligatoire pour une mission AT médicale.',
                    'NATURE_ACCIDENT_REQUISE'
                );
            }
            if (!NATURES_ACCIDENT_VALIDES.contains(req.natureAccidentTravail)) {
                throw new AM_MissionException(
                    'Nature de l\'accident invalide. Valeurs acceptées : '
                        + String.join(new List<String>(NATURES_ACCIDENT_VALIDES), ', '),
                    'NATURE_ACCIDENT_INVALIDE'
                );
            }
        }

        if ('Consolidation AT'.equalsIgnoreCase(req.natureMission)
            && String.isBlank(req.dateConsolidation)) {
            throw new AM_MissionException(
                'La date de consolidation est obligatoire pour une Consolidation AT.',
                'DATE_CONSOLIDATION_REQUISE'
            );
        }

        if (req.tauxIPP != null && (req.tauxIPP < 0 || req.tauxIPP > 100)) {
            throw new AM_MissionException(
                'Le taux IPP doit être compris entre 0 et 100.',
                'TAUX_IPP_INVALIDE'
            );
        }
    }

    // ─── enrich — champs Médecin × AT ────────────────────────────────────────

    public void enrich(Mission__c m, AM_MissionCreateRequest req) {
        // Date accident → Date_survenance__c (champ existant le plus proche)
        if (String.isNotBlank(req.dateAccident)) {
            m.Date_survenance__c  = Date.valueOf(req.dateAccident);
        }
        m.Type_de_sinistre__c = 'Maladie professionnelle'.equalsIgnoreCase(req.natureAccidentTravail)
            ? 'MP' : (String.isNotBlank(req.natureAccidentTravail) ? 'AT' : null);
        // TODO: créer DateConsolidation__c, DIPP__c, Taux_IPP__c, Rente_AT__c,
        //       Bareme_AT__c, Delai_Rapport_Jours__c, Priorite__c sur Mission__c
    }
}