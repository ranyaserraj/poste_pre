/**
 * DetailMissionAvocatController
 * ─────────────────────────────────────────────────────────────────────────────
 * Contrôleur pour le composant detailMissionAvocat
 * ─────────────────────────────────────────────────────────────────────────────
 */
public with sharing class DetailMissionAvocatController {

    // ← Cache statique des labels de juridiction
    private static Map<String, String> juridictionLabelsMap;

    // ═════════════════════════════════════════════════════════════════════════
    // GET MISSION DETAIL — Mission mère (INCHANGÉ)
    // ═════════════════════════════════════════════════════════════════════════

    @AuraEnabled(cacheable=true)
    public static Mission__c getMissionDetail(Id missionId) {
        try {
            if (missionId == null) {
                throw new AuraHandledException('missionId est obligatoire.');
            }

            return [
                SELECT
                    Id,
                    Numero_mission__c,
                    Statut__c,
                    Motif_Rejet__c,
                    Branche__c,
                    Nature_Mission__c,
                    Type_Prestataire__c,
                    Date_de_nomination__c,
                    Date_survenance__c,
                    Numero_police__c,
                    Numero_sinistre__c,
                    isPremission__c,
                    Numero_de_dossier_tribunal__c,
                    Degre_de_tribunal__c,
                    Juridiction__c,
                    Nature_de_dossier__c,
                    ReferencePrestataire__c,
                    Prestataire__c,
                    Prestataire__r.Name,
                    ParentId__c,
                    Type_de_mission__c,
                    Id_Externe_API__c,
                    Statut_API__c,
                    Personnes_impliquees__c
                FROM Mission__c
                WHERE Id = :missionId
                LIMIT 1
            ];

        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException('Erreur getMissionDetail : ' + e.getMessage());
        }
    }


    // ═════════════════════════════════════════════════════════════════════════
    // GET PHASES ENFANTS — Juridiction__c = LABEL (MODIFIÉ ICI UNIQUEMENT)
    // ═════════════════════════════════════════════════════════════════════════

    @AuraEnabled(cacheable=true)
    public static List<Mission__c> getPhasesEnfants(Id missionMereId) {
        try {
            if (missionMereId == null) return new List<Mission__c>();

            // ← Étape 1 : Charger le cache des labels (une seule fois)
            if (juridictionLabelsMap == null) {
                juridictionLabelsMap = new Map<String, String>();
                for (Schema.PicklistEntry entry : Mission__c.Juridiction__c.getDescribe().getPicklistValues()) {
                    if (entry.isActive()) {
                        juridictionLabelsMap.put(entry.getValue(), entry.getLabel());
                    }
                }
            }

            // ← Étape 2 : Récupérer les phases
            List<Mission__c> phases = [
                SELECT
                    Id,
                    Numero_mission__c,
                    Statut__c,
                    Branche__c,
                    Nature_Mission__c,
                    Degre_de_tribunal__c,
                    Juridiction__c,
                    Numero_de_dossier_tribunal__c,
                    Date_de_nomination__c,
                    Numero_de_role__c       
                FROM Mission__c
                WHERE ParentId__c = :missionMereId
                ORDER BY CreatedDate ASC
            ];

            // ← Étape 3 : Remplacer la valeur API par le LABEL
            for (Mission__c ph : phases) {
                if (ph.Juridiction__c != null && juridictionLabelsMap.containsKey(ph.Juridiction__c)) {
                    ph.Juridiction__c = juridictionLabelsMap.get(ph.Juridiction__c);
                }
            }

            return phases;

        } catch (Exception e) {
            throw new AuraHandledException('Erreur getPhasesEnfants : ' + e.getMessage());
        }

    }
 @AuraEnabled(cacheable=true)
    public static List<PersonneWrapper> getPersonnesConcernees(Id missionId) {
        try {
            if (missionId == null) {
                throw new AuraHandledException('missionId est obligatoire.');
            }

            // Récupérer la mission pour trouver son ParentId__c si c'est une phase
            Mission__c mission = [
                SELECT Id, ParentId__c, Personnes_impliquees__c
                FROM Mission__c 
                WHERE Id = :missionId 
                LIMIT 1
            ];

            // Déterminer l'ID de la mission mère
            Id missionMereId = (mission.ParentId__c != null) ? mission.ParentId__c : missionId;

            // Si on est sur une phase, requêter la mission mère pour avoir les personnes
            Mission__c missionMere;
            if (mission.ParentId__c != null) {
                missionMere = [
                    SELECT Personnes_impliquees__c 
                    FROM Mission__c 
                    WHERE Id = :missionMereId 
                    LIMIT 1
                ];
            } else {
                missionMere = mission;
            }

            // Parser le champ texte
            return parsePersonnes(missionMere.Personnes_impliquees__c);

        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException('Erreur getPersonnesConcernees : ' + e.getMessage());
        }
    }

    // ── Parser le champ Personnes_impliquees__c ─────────────────────────────
    private static List<PersonneWrapper> parsePersonnes(String personnesStr) {
        List<PersonneWrapper> result = new List<PersonneWrapper>();
        
        if (String.isBlank(personnesStr)) return result;

        // Format : type|civilite|nom|prenom|dateNaissance|etatSante
        // Une personne par ligne
        List<String> lignes = personnesStr.split('\n');
        
        for (String ligne : lignes) {
            if (String.isBlank(ligne)) continue;
            
            List<String> parts = ligne.split('\\|');
            if (parts.size() >= 5) {
                PersonneWrapper p = new PersonneWrapper();
                p.type          = parts[0].trim();
                p.civilite      = parts.size() > 1 ? parts[1].trim() : '';
                p.nom           = parts.size() > 2 ? parts[2].trim() : '';
                p.prenom        = parts.size() > 3 ? parts[3].trim() : '';
                p.dateNaissance = parts.size() > 4 ? parts[4].trim() : '';
                p.etatSante     = parts.size() > 5 ? parts[5].trim() : '';
                p.initiales     = getInitiales(p.prenom, p.nom);
                
                result.add(p);
            }
        }
        
        return result;
    }

    private static String getInitiales(String prenom, String nom) {
        String p = (prenom != null && prenom.length() > 0) ? prenom.substring(0, 1).toUpperCase() : '';
        String n = (nom != null && nom.length() > 0) ? nom.substring(0, 1).toUpperCase() : '';
        return p + n;
    }

    // ── Wrapper pour retourner au LWC ────────────────────────────────────────
    public class PersonneWrapper {
        @AuraEnabled public String type          { get; set; }
        @AuraEnabled public String civilite      { get; set; }
        @AuraEnabled public String nom           { get; set; }
        @AuraEnabled public String prenom        { get; set; }
        @AuraEnabled public String dateNaissance { get; set; }
        @AuraEnabled public String etatSante     { get; set; }
        @AuraEnabled public String initiales     { get; set; }
    }
    
}