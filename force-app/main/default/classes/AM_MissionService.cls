/**
 * @class       AM_MissionService
 * @description Service orchestrant la création de mission via le Composite Strategy.
 *
 *              Séquence d'exécution garantie :
 *                1.  Savepoint (atomicité)
 *                2.  Factory.getStrategy(type, branche)
 *                3.  strategy.validate(req)          ← type + branche
 *                4.  Mission__c m = new Mission__c()
 *                5.  MissionDomain.enrichCommun(m, req)
 *                6.  strategy.enrich(m, req)          ← type + branche
 *                7.  insert m                         ← 1 seul DML
 *                8.  insertDocumentLinks(m.Id, req)
 *                9.  EventBus.publish(MissionCreee__e)
 *                10. return MissionCreateResponse(succes)
 *
 *              Rollback complet sur AM_MissionException ou Exception générique.
 *
 * @pattern     Service Layer / Orchestrator
 * @layer       Couche 3 — Service
 * @prefix      AM_ (Assurance Missions)
 *
 * @author      MissionLife360
 * @version     2.0
 * @date        2025
 */
public with sharing class AM_MissionService {

    // ─── Validation des champs obligatoires transverses (Couche 1 — REST Resource) ──

    /**
     * Valide les champs obligatoires minimaux communs à toutes les combinaisons.
     * Appelée par la REST Resource AVANT de déléguer au Service.
     *
     * @param  req  DTO de requête
     * @throws AM_MissionException si champ obligatoire manquant
     */
    public static void validerChampsObligatoires(AM_MissionCreateRequest req) {
        if (req == null) {
            throw new AM_MissionException('La requête est nulle.', 'REQUEST_NULL');
        }
        if (String.isBlank(req.typePrestataire)) {
            throw new AM_MissionException(
                'Le type de prestataire est obligatoire.', 'TYPE_PRESTATAIRE_REQUIS'
            );
        }
        if (String.isBlank(req.brancheMission)) {
            throw new AM_MissionException(
                'La branche de mission est obligatoire.', 'BRANCHE_MISSION_REQUISE'
            );
        }
    }

    // ─── Point d'entrée principal ─────────────────────────────────────────────

    /**
     * Crée une Mission__c via le Composite Strategy Pattern.
     *
     * @param  req  DTO de requête (tous champs transverses + champs spécifiques optionnels)
     * @return      AM_MissionCreateResponse avec sfId + numeroMission si succès
     * @throws      AM_MissionException propagée à la REST Resource pour HTTP 422
     */
    public static AM_MissionCreateResponse createMission(AM_MissionCreateRequest req) {

        Savepoint sp = Database.setSavepoint();

        try {
            // ── 1. Factory — résolution type × branche ────────────────────────
            AM_AbstractMissionStrategy strategy =
                AM_MissionStrategyFactory.getStrategy(
                    req.typePrestataire,
                    req.brancheMission
                );

            // ── 2. Validation — type puis branche (Template Method) ───────────
            strategy.validate(req);

            // ── 3. Construction du SObject ────────────────────────────────────
            Mission__c mission = new Mission__c();

            // ── 4. Enrichissement commun (Domain — avant les strategies) ──────
            AM_MissionDomain.enrichCommun(mission, req);

            // ── 5. Enrichissement polymorphe type + branche ───────────────────
            strategy.enrich(mission, req);

// ── 6. DML unique ─────────────────────────────────────────────────────
insert mission;



// ── 8. Liaison documents ──────────────────────────────────────────────
if (req.listeDocuments != null && !req.listeDocuments.isEmpty()) {
    insertDocumentLinks(mission.Id, req.listeDocuments);
}

// ── 9. Réponse succès ─────────────────────────────────────────────────
return new AM_MissionCreateResponse(
    mission.Id,
    mission.Numero_mission2__c,    
    mission.Statut__c
);

        } catch (AM_MissionException e) {
            Database.rollback(sp);
            throw e;  // propagée à la REST Resource → HTTP 422

        } catch (Exception e) {
            Database.rollback(sp);
            throw new AM_MissionException(e.getMessage(), 'INTERNAL_ERROR');
        }
    }

    // ─── Méthode privée : liaison documents ──────────────────────────────────

    private static void insertDocumentLinks(
        Id missionId,
        List<AM_MissionCreateRequest.AM_DocumentRef> listeDocuments
    ) {
        List<ContentDocumentLink> liens = new List<ContentDocumentLink>();

        for (AM_MissionCreateRequest.AM_DocumentRef docRef : listeDocuments) {
            if (String.isNotBlank(docRef.idDocument)) {
                ContentDocumentLink lien = new ContentDocumentLink();
                lien.LinkedEntityId    = missionId;
                lien.ContentDocumentId = (Id) docRef.idDocument;
                lien.ShareType         = 'V';
                lien.Visibility        = 'AllUsers';
                liens.add(lien);
            }
        }

        if (!liens.isEmpty()) {
            insert liens;
        }
    }
}