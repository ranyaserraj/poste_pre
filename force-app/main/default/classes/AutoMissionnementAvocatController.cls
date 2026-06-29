/**
 * AutoMissionnementAvocatController — VERSION MISE À JOUR
 * ─────────────────────────────────────────────────────────────────────────────
 * Modifications apportées :
 *   1. getBranches()    — ContactId remplacé par AccountId direct sur User
 *   2. createMission()  — ContactId remplacé par AccountId direct sur User
 *   3. createMission()  — appelle AutoMissionnementApiService.sendMissionAsync()
 *   4. Retourne MissionResult (salesforceId + message) au lieu d'un Id simple
 * ─────────────────────────────────────────────────────────────────────────────
 */
public with sharing class AutoMissionnementAvocatController {

    // ─── Wrapper retourné au LWC ──────────────────────────────────────────────
    public class MissionResult {
        @AuraEnabled public String salesforceId { get; set; }
        @AuraEnabled public String message      { get; set; }

        public MissionResult(String sfId, String msg) {
            this.salesforceId = sfId;
            this.message      = msg;
        }
    }

    public class PicklistOption {
        @AuraEnabled public String label { get; set; }
        @AuraEnabled public String value { get; set; }

        public PicklistOption(String label, String value) {
            this.label = label;
            this.value = value;
        }
    }
@AuraEnabled(cacheable=true)
public static Map<String, Object> getGateInfo() {
    Map<String, Object> result = new Map<String, Object>{
        'accountId' => null,
        'accountRecordTypeDeveloperName' => null
    };
    
    try {
        Id userId = UserInfo.getUserId();
        
        List<User> users = [
            SELECT AccountId 
            FROM User 
            WHERE Id = :userId 
            LIMIT 1
        ];
        
        if (users.isEmpty() || users[0].AccountId == null) return result;
        
        Account account = [
            SELECT Id, RecordType.DeveloperName
            FROM Account
            WHERE Id = :users[0].AccountId
            LIMIT 1
        ];
        
        result.put('accountId', account.Id);
        result.put('accountRecordTypeDeveloperName', account.RecordType.DeveloperName);
        
        return result;
        
    } catch (Exception e) {
        throw new AuraHandledException(e.getMessage());
    }
}
    // ─────────────────────────────────────────────
    // Récupérer les branches autorisées
    // ─────────────────────────────────────────────
    @AuraEnabled(cacheable=true)
    public static List<String> getBranches() {
        try {
            Id userId = UserInfo.getUserId();

            // ── Toutes les branches actives du schéma ────────────────────────
            List<String> toutesLesBranches = new List<String>();
            for (Schema.PicklistEntry entry : Mission__c.Branche__c.getDescribe().getPicklistValues()) {
                if (entry.isActive()) toutesLesBranches.add(entry.getValue());
            }

            // ── AccountId directement sur User (pas besoin de Contact) ────────
            List<User> users = [SELECT AccountId FROM User WHERE Id = :userId LIMIT 1];
            if (users.isEmpty() || users[0].AccountId == null) {
                return toutesLesBranches;
            }

            // ── Branches agréées sur le compte prestataire ────────────────────
            Account comptePrestataire = [
                SELECT Branches__c
                FROM Account
                WHERE Id = :users[0].AccountId
                LIMIT 1
            ];
            if (String.isBlank(comptePrestataire.Branches__c)) {
                return toutesLesBranches;
            }

            // ── Intersection branches agréées ∩ branches actives ──────────────
            Set<String> branchesAgreesSet = new Set<String>(
                comptePrestataire.Branches__c.split(';')
            );
            List<String> result = new List<String>();
            for (String b : toutesLesBranches) {
                if (branchesAgreesSet.contains(b)) result.add(b);
            }
            return result;

        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException('Erreur getBranches : ' + e.getMessage());
        }
    }

    // ─────────────────────────────────────────────
    // Natures de mission (picklist dépendante)
    // ─────────────────────────────────────────────
@AuraEnabled(cacheable=true)
public static List<PicklistOption> getNaturesMission(String branche) {
    List<PicklistOption> natures = new List<PicklistOption>();
    try {
        if (String.isBlank(branche)) return natures;

        // Filtre par VALUE SF (pas label)
        Set<String> valeursAvocatAutorisees = new Set<String>{
            'PJR', 'DC', 'CDRA', 'PSL', 'DPV'
        };

        Schema.DescribeFieldResult controllerField = Mission__c.Branche__c.getDescribe();
        Schema.DescribeFieldResult dependentField  = Mission__c.Nature_Mission__c.getDescribe();
        List<Schema.PicklistEntry> controllerEntries = controllerField.getPicklistValues();

        Integer brancheIndex = -1;
        for (Integer i = 0; i < controllerEntries.size(); i++) {
            if (controllerEntries[i].getValue() == branche) {
                brancheIndex = i;
                break;
            }
        }
        if (brancheIndex == -1) return natures;

        for (Schema.PicklistEntry entry : dependentField.getPicklistValues()) {
            if (!entry.isActive()) continue;
            String validFor = getValidFor(entry);
            if (!isValidForIndex(validFor, brancheIndex)) continue;
            if (valeursAvocatAutorisees.contains(entry.getValue())) {
                natures.add(new PicklistOption(entry.getLabel(), entry.getValue()));
            }
        }

    } catch (Exception e) {
        throw new AuraHandledException('Erreur natures : ' + e.getMessage());
    }
    return natures;
}

    // ─────────────────────────────────────────────
    // Picklists simples
    // ─────────────────────────────────────────────
    @AuraEnabled(cacheable=true)
    public static List<String> getTypeSinistre() {
        List<String> values = new List<String>();
        try {
            for (Schema.PicklistEntry entry : Mission__c.Type_de_sinistre__c.getDescribe().getPicklistValues()) {
                if (entry.isActive()) values.add(entry.getValue());
            }
        } catch (Exception e) {
            throw new AuraHandledException('Erreur type sinistre : ' + e.getMessage());
        }
        return values;
    }

    @AuraEnabled(cacheable=true)
    public static List<String> getNatureDossier() {
        List<String> values = new List<String>();
        try {
            for (Schema.PicklistEntry entry : Mission__c.Nature_de_dossier__c.getDescribe().getPicklistValues()) {
                if (entry.isActive()) values.add(entry.getValue());
            }
        } catch (Exception e) {
            throw new AuraHandledException('Erreur nature dossier : ' + e.getMessage());
        }
        return values;
    }
    @AuraEnabled(cacheable=true)
public static String getCurrentUserType() {
    User u = [SELECT tech_typePrestataire__c FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
    return u.tech_typePrestataire__c;
}
    @AuraEnabled(cacheable=true)
    public static List<PicklistOption> getJuridictions() {
        List<PicklistOption> options = new List<PicklistOption>();
        try {
            for (Schema.PicklistEntry entry : Mission__c.Juridiction__c.getDescribe().getPicklistValues()) {
                if (entry.isActive()) {
                    options.add(new PicklistOption(entry.getLabel(), entry.getValue()));
                }
            }
        } catch (Exception e) {
            throw new AuraHandledException('Erreur juridictions : ' + e.getMessage());
        }
        return options;
    }

    // ═════════════════════════════════════════════════════════════════════════
    // CRÉATION DE MISSION — avec appel API externe
    // ═════════════════════════════════════════════════════════════════════════

    @AuraEnabled
    public static MissionResult createMission(Mission__c mission) {
        try {
            // ── 1. Record Type Avocat ────────────────────────────────────────
            RecordType rtAvocat = [
                SELECT Id
                FROM RecordType
                WHERE SObjectType = 'Mission__c'
                AND Name = 'Avocat'
                LIMIT 1
            ];

            mission.RecordTypeId         = rtAvocat.Id;
            mission.Type_de_mission__c   = 'Auto-missionnement';
            mission.Type_Prestataire__c  = 'Avocat';
            mission.Degre_de_tribunal__c = '1ère instance';
            mission.ParentId__c          = null;

            // ── 2. Insert dans Salesforce ────────────────────────────────────
            insert mission;

            // ── 3. Auto-stocker prestataire (AccountId direct sur User) ───────
            Id userId = UserInfo.getUserId();
            List<User> users = [SELECT AccountId FROM User WHERE Id = :userId LIMIT 1];
            if (!users.isEmpty() && users[0].AccountId != null) {
                mission.Prestataire__c = users[0].AccountId;
                update mission;
            }

            // ── 4. Appel API externe asynchrone (@future callout) ────────────
            //    Protégé par try/catch : un échec API ne bloque pas la création SF
            try {
                AutoMissionnementApiService.sendMissionAsync(mission.Id);
            } catch (Exception apiEx) {
                System.debug(LoggingLevel.WARN,
                    '[createMission] Appel API différé échoué : ' + apiEx.getMessage());
            }

            // ── 5. Retour au LWC ─────────────────────────────────────────────
            return new MissionResult(
                mission.Id,
                'Mission créée avec succès. Synchronisation API en cours...'
            );

        } catch (DmlException e) {
            throw new AuraHandledException('Erreur création : ' + e.getDmlMessage(0));
        } catch (Exception e) {
            throw new AuraHandledException('Erreur inattendue : ' + e.getMessage());
        }
    }

    // ═════════════════════════════════════════════════════════════════════════
    // HELPERS — Décodage picklist dépendante
    // ═════════════════════════════════════════════════════════════════════════

    private static String getValidFor(Schema.PicklistEntry entry) {
        String entryJson = JSON.serialize(entry);
        Map<String, Object> entryMap = (Map<String, Object>) JSON.deserializeUntyped(entryJson);
        return (String) entryMap.get('validFor');
    }

    private static Boolean isValidForIndex(String validFor, Integer index) {
        if (String.isBlank(validFor)) return false;
        Blob decoded      = EncodingUtil.base64Decode(validFor);
        String hexString  = EncodingUtil.convertToHex(decoded);
        Integer byteIndex = index / 8;
        Integer bitIndex  = 7 - Math.mod(index, 8);
        if (byteIndex * 2 + 2 > hexString.length()) return false;
        String byteHex  = hexString.substring(byteIndex * 2, byteIndex * 2 + 2);
        Integer byteVal = hexStringToInt(byteHex);
        return (byteVal & (1 << bitIndex)) != 0;
    }

    private static Integer hexStringToInt(String hex) {
        if (String.isBlank(hex)) return 0;
        hex = hex.toUpperCase();
        Integer result = 0;
        Map<String, Integer> hexMap = new Map<String, Integer>{
            '0'=>0,'1'=>1,'2'=>2,'3'=>3,'4'=>4,
            '5'=>5,'6'=>6,'7'=>7,'8'=>8,'9'=>9,
            'A'=>10,'B'=>11,'C'=>12,'D'=>13,'E'=>14,'F'=>15
        };
        for (Integer i = 0; i < hex.length(); i++) {
            String c = hex.substring(i, i + 1);
            Integer v = hexMap.get(c);
            if (v == null) return 0;
            result = (result * 16) + v;
        }
        return result;
    }
}