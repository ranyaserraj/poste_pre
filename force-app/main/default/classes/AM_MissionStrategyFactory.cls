/**
 * @class       AM_MissionStrategyFactory
 * @description Factory composite résolvant la strategy appropriée
 *              à partir de deux dimensions : typePrestataire × brancheMission.
 *
 *              Algorithme :
 *                1. BASE.get(typePrestataire)         → base strategy (obligatoire)
 *                2. SUB.get(type + '_' + branche)     → sub-strategy (optionnelle)
 *                3. base.subStrategy = sub (ou null)
 *                4. return base
 *
 *              Étendre le pattern = 1 ligne dans BASE ou SUB.
 *              Zéro modification dans Service, RestResource ou Domain.
 *
 * @pattern     Factory Method + Open/Closed Principle
 * @layer       Couche 4a — Factory composite
 * @prefix      AM_ (Assurance Missions)
 *
 * @author      MissionLife360
 * @version     2.0
 * @date        2025
 */
public with sharing class AM_MissionStrategyFactory {

    // ─── Strategies de base — par type de prestataire ────────────────────────
    private static final Map<String, AM_AbstractMissionStrategy> BASE =
        new Map<String, AM_AbstractMissionStrategy>{
            'Avocat'    => new AM_AvocatMissionStrategy(),
            'Médecin'   => new AM_MedecinMissionStrategy(),
            'Expert RD' => new AM_ExpertRDMissionStrategy(),
            'Direct'    => new AM_DirectMissionStrategy(),
            'Clinique'  => new AM_CliniqueMissionStrategy(),
            'Opticien'  => new AM_OpticienMissionStrategy()
        };

    // ─── Sub-strategies — par clé composite 'type_branche' ───────────────────
    // Clés acceptées : label BFF complet OU code court (AT, Autocorporel, RD, Santé)
    private static final Map<String, AM_IBranchMissionSubStrategy> SUB =
        new Map<String, AM_IBranchMissionSubStrategy>{
            // Avocat × AT
            'Avocat_Sinistres Accident de travail'   => new AM_AvocatATSubStrategy(),
            'Avocat_AT'                              => new AM_AvocatATSubStrategy(),
            // Avocat × Autocorporel
            'Avocat_Automobile'                      => new AM_AvocatAutoSubStrategy(),
            'Avocat_Autocorporel'                    => new AM_AvocatAutoSubStrategy(),
            // Avocat × RD
            'Avocat_RD'                              => new AM_AvocatRDSubStrategy(),

            // Médecin × AT
            'Médecin_Sinistres Accident de travail'  => new AM_MedecinATSubStrategy(),
            'Médecin_AT'                             => new AM_MedecinATSubStrategy(),
            // Médecin × Santé
            'Médecin_Santé'                          => new AM_MedecinSanteSubStrategy(),

            // Expert RD × RD (seule branche autorisée)
            'Expert RD_RD'                           => new AM_ExpertRDRDSubStrategy(),

            // Direct × AT
            'Direct_Sinistres Accident de travail'   => new AM_DirectATSubStrategy(),
            'Direct_AT'                              => new AM_DirectATSubStrategy(),

            // Clinique × branche
            'Clinique_Sinistres Accident de travail' => new AM_ClinicueATSubStrategy(),
            'Clinique_AT'                            => new AM_ClinicueATSubStrategy(),
            'Clinique_Santé'                         => new AM_CliniqueSanteSubStrategy(),

            // Opticien × Santé
            'Opticien_Santé'                         => new AM_OpticienSanteSubStrategy()
        };

    // ─── Point d'entrée ───────────────────────────────────────────────────────

    /**
     * Résout et retourne la strategy appropriée.
     *
     * @param  typePrestataire  Valeur de MissionCreateRequest.typePrestataire
     * @param  brancheMission   Valeur de MissionCreateRequest.brancheMission
     * @return                  AM_AbstractMissionStrategy avec subStrategy injectée
     * @throws AM_MissionException si typePrestataire inconnu
     */
    public static AM_AbstractMissionStrategy getStrategy(
            String typePrestataire, String brancheMission) {

        // 1. Résolution de la base strategy (obligatoire)
        AM_AbstractMissionStrategy base = BASE.get(typePrestataire);
        if (base == null) {
            throw new AM_MissionException(
                'Type prestataire inconnu : ' + typePrestataire
                    + '. Valeurs acceptées : Avocat, Médecin, Expert RD, Direct',
                'TYPE_PRESTATAIRE_INCONNU'
            );
        }

        // 2. Injection de la sub-strategy (null = fallback silencieux)
        String cleComposite = typePrestataire + '_' + brancheMission;
        base.subStrategy = SUB.get(cleComposite);  // null si combinaison non enregistrée

        return base;
    }
}