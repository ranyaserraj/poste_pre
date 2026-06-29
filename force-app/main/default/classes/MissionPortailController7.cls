public with sharing class MissionPortailController7 {

    /* ══════════════════════════════════════════════════════
       1. getMissions
       ══════════════════════════════════════════════════════ */

    @AuraEnabled(cacheable=true)
    public static List<MissionWrapper> getMissions() {
        try {
            User currentUser = [
                SELECT AccountId, Account.RecordTypeId, Account.RecordType.DeveloperName
                FROM User
                WHERE Id = :UserInfo.getUserId()
                LIMIT 1
            ];

            if (currentUser.AccountId == null) {
                return new List<MissionWrapper>();
            }

            Id missionRecordTypeId = resolveMissionRecordTypeId(
                currentUser.Account.RecordTypeId,
                currentUser.Account.RecordType.DeveloperName
            );
            return fetchMissions(currentUser.AccountId, missionRecordTypeId);

        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    /* ══════════════════════════════════════════════════════
       KPIs accueil — compteurs missions / PEC du prestataire connecté
       ══════════════════════════════════════════════════════ */
    @AuraEnabled(cacheable=true)
    public static Map<String, Integer> getMissionKpis() {
        Map<String, Integer> k = new Map<String, Integer>{
            'initiees' => 0, 'pecEnAttente' => 0, 'pecAccordees' => 0,
            'complement' => 0, 'pecRejetees' => 0, 'enCours' => 0, 'cloturees' => 0
        };

        User u = [SELECT AccountId FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
        if (u.AccountId == null) {
            return k;
        }
        Id acc = u.AccountId;

        k.put('initiees',     [SELECT COUNT() FROM Mission__c WHERE Prestataire__c = :acc AND Statut__c = 'Initiée']);
        k.put('pecEnAttente', [SELECT COUNT() FROM Mission__c WHERE Prestataire__c = :acc AND Type_de_prestation__c = 'Mission' AND Statut_PEC__c = null]);
        k.put('pecAccordees', [SELECT COUNT() FROM Mission__c WHERE Prestataire__c = :acc AND Statut_PEC__c = 'ACCORDE']);
        k.put('complement',   [SELECT COUNT() FROM Mission__c WHERE Prestataire__c = :acc AND Statut_PEC__c = 'DEMANDE_COMPLEMENT']);
        k.put('pecRejetees',  [SELECT COUNT() FROM Mission__c WHERE Prestataire__c = :acc AND Statut_PEC__c = 'REJETE']);
        k.put('enCours',      [SELECT COUNT() FROM Mission__c WHERE Prestataire__c = :acc AND Statut__c != null AND Statut__c != 'Initiée']);
        k.put('cloturees',    [SELECT COUNT() FROM Mission__c WHERE Prestataire__c = :acc AND Statut__c = 'Cloturee']);

        return k;
    }

    @AuraEnabled(cacheable=true)
    public static Map<String, Integer> getMedecinKpis() {
        Map<String, Integer> k = new Map<String, Integer>{
            'missionsInitiees'       => 0,
            'missionsPrisesEnCharge' => 0,
            'missionsEnCours'        => 0,
            'rapportsEnvoyes'        => 0,
            'missionsRejetees'       => 0,
            'missionsCloturees'      => 0
        };

        Id acc = resolvePrestataireAccountId();
        if (acc == null) {
            return k;
        }

        Id missionRtId = resolveMissionRecordTypeId();

        List<AggregateResult> rows;
        if (missionRtId != null) {
            rows = [
                SELECT Statut__c st, COUNT(Id) cnt
                FROM   Mission__c
                WHERE  Prestataire__c = :acc
                AND    RecordTypeId   = :missionRtId
                GROUP BY Statut__c
            ];
        } else {
            rows = [
                SELECT Statut__c st, COUNT(Id) cnt
                FROM   Mission__c
                WHERE  Prestataire__c = :acc
                GROUP BY Statut__c
            ];
        }

        for (AggregateResult ar : rows) {
            String  statut = (String)  ar.get('st');
            Integer cnt    = (Integer) ar.get('cnt');

            if      (statut == 'Initiée')                  k.put('missionsInitiees',       cnt);
            else if (statut == 'Prise en charge')          k.put('missionsPrisesEnCharge', cnt);
            else if (statut == 'En cours de traitement')   k.put('missionsEnCours',        cnt);
            else if (statut == 'Rapport envoyé')           k.put('rapportsEnvoyes',        cnt);
            else if (statut == 'Rejetée')                  k.put('missionsRejetees',       cnt);
            else if (statut == 'Cloturee')                 k.put('missionsCloturees',      cnt);
        }

        return k;
    }

    private static Id resolvePrestataireAccountId() {
        User u = [
            SELECT AccountId, Contact.AccountId
            FROM   User
            WHERE  Id = :UserInfo.getUserId()
            LIMIT  1
        ];
        if (u.AccountId != null) {
            return u.AccountId;
        }
        return u.Contact != null ? u.Contact.AccountId : null;
    }

    private static List<MissionWrapper> fetchMissions(Id accountId, Id missionRecordTypeId) {
        List<Mission__c> missions;

        if (missionRecordTypeId != null) {
            missions = [
                SELECT Id, Name, Numero_mission__c, Statut__c, Nature_Mission__c, Branche__c,
                       Date_nomination__c, Date_survenance__c, Date_convocation__c,
                       Date_echeance__c, Date_cloture__c, Numero_sinistre__c,
                       Reference_dossier__c, Echanges_non_lus__c, Rapport_depose__c,
                       Prestataire__r.Name, RecordTypeId
                FROM Mission__c
                WHERE Prestataire__c = :accountId
                AND   RecordTypeId   = :missionRecordTypeId
                ORDER BY Numero_mission__c DESC
                LIMIT 100
            ];
        } else {
            missions = [
                SELECT Id, Name, Numero_mission__c, Statut__c, Nature_Mission__c, Branche__c,
                       Date_nomination__c, Date_survenance__c, Date_convocation__c,
                       Date_echeance__c, Date_cloture__c, Numero_sinistre__c,
                       Reference_dossier__c, Echanges_non_lus__c, Rapport_depose__c,
                       Prestataire__r.Name, RecordTypeId
                FROM Mission__c
                WHERE Prestataire__c = :accountId
                ORDER BY Numero_mission__c DESC
                LIMIT 100
            ];
        }

        List<MissionWrapper> result = new List<MissionWrapper>();
        for (Mission__c m : missions) {
            result.add(new MissionWrapper(m));
        }
        return result;
    }

    /* ══════════════════════════════════════════════════════
       2. getMissionRecordTypeName
       ══════════════════════════════════════════════════════ */

    @AuraEnabled(cacheable=true)
    public static String getMissionRecordTypeName(Id accountRecordTypeId, String accountRecordTypeDeveloperName) {
        try {
            String accountDeveloperName = null;

            if (accountRecordTypeId != null) {
                RecordType accountRt = [
                    SELECT DeveloperName
                    FROM   RecordType
                    WHERE  Id = :accountRecordTypeId
                    LIMIT  1
                ];
                if (accountRt != null && !String.isBlank(accountRt.DeveloperName)) {
                    accountDeveloperName = accountRt.DeveloperName;
                }
            }

            if (String.isBlank(accountDeveloperName)) {
                accountDeveloperName = accountRecordTypeDeveloperName;
            }

            if (String.isBlank(accountDeveloperName)) {
                User currentUser = [
                    SELECT Account.RecordType.DeveloperName
                    FROM   User
                    WHERE  Id = :UserInfo.getUserId()
                    LIMIT  1
                ];
                if (currentUser.Account == null) {
                    return null;
                }
                accountDeveloperName = currentUser.Account.RecordType.DeveloperName;
            }

            if (String.isBlank(accountDeveloperName)) return null;

            List<RecordType> missionRts = [
                SELECT DeveloperName
                FROM   RecordType
                WHERE  SObjectType   = 'Mission__c'
                AND    DeveloperName = :accountDeveloperName
                AND    IsActive      = true
                LIMIT  1
            ];

            return missionRts.isEmpty() ? null : missionRts[0].DeveloperName;

        } catch (Exception e) {
            System.debug('Erreur getMissionRecordTypeName: ' + e.getMessage());
            return null;
        }
    }

    /* ══════════════════════════════════════════════════════
       3. getStatutPicklistValues
       SANS PARAMETRES — résout automatiquement depuis le user connecté
       ══════════════════════════════════════════════════════ */

    @AuraEnabled(cacheable=true)
    public static List<PicklistOption> getStatutPicklistValues() {
        try {
            Id missionRtId = resolveMissionRecordTypeId();
            System.debug('>>> getStatutPicklistValues - missionRtId=' + missionRtId);
            return buildStatutOptions(missionRtId);
        } catch (Exception e) {
            System.debug('Erreur getStatutPicklistValues: ' + e.getMessage());
            return new List<PicklistOption>();
        }
    }

    private static List<PicklistOption> buildStatutOptions(Id missionRtId) {
        List<PicklistOption> result = new List<PicklistOption>();
        Schema.DescribeSObjectResult objDesc = Schema.SObjectType.Mission__c;
        Schema.DescribeFieldResult fieldDesc = objDesc.fields.getMap().get('Statut__c').getDescribe();

        if (missionRtId == null) {
            System.debug('>>> buildStatutOptions - missionRtId null, fallback toutes valeurs');
            for (Schema.PicklistEntry entry : fieldDesc.getPicklistValues()) {
                if (entry.isActive()) {
                    result.add(new PicklistOption(entry.getLabel(), entry.getValue()));
                }
            }
            return result;
        }

        List<Schema.RecordTypeInfo> rtInfos = objDesc.getRecordTypeInfos();
        Integer rtIndex = -1;
        for (Integer i = 0; i < rtInfos.size(); i++) {
            if (rtInfos[i].getRecordTypeId() == missionRtId) {
                rtIndex = i;
                break;
            }
        }

        System.debug('>>> buildStatutOptions - rtIndex=' + rtIndex + ' pour missionRtId=' + missionRtId);

        if (rtIndex == -1) {
            System.debug('>>> buildStatutOptions - rtIndex=-1, fallback toutes valeurs');
            for (Schema.PicklistEntry entry : fieldDesc.getPicklistValues()) {
                if (entry.isActive()) {
                    result.add(new PicklistOption(entry.getLabel(), entry.getValue()));
                }
            }
            return result;
        }

        for (Schema.PicklistEntry entry : fieldDesc.getPicklistValues()) {
            if (!entry.isActive()) continue;
            String validFor = getValidFor(entry);
            Boolean isValid = isValidForIndex(validFor, rtIndex);
            if (isValid) {
                result.add(new PicklistOption(entry.getLabel(), entry.getValue()));
            }
        }
        
        System.debug('>>> buildStatutOptions - result size=' + result.size());
        return result;
    }

    /* ══════════════════════════════════════════════════════
       4. getBranchePicklistValues
       SANS PARAMETRES — résout automatiquement depuis le user connecté
       ══════════════════════════════════════════════════════ */

    @AuraEnabled(cacheable=true)
    public static List<PicklistOption> getBranchePicklistValues() {
        try {
            Id missionRtId = resolveMissionRecordTypeId();
            System.debug('>>> getBranchePicklistValues - missionRtId=' + missionRtId);
            Set<String> branchesAgrees = getBranchesAgreesCompte();
            System.debug('>>> getBranchePicklistValues - branchesAgrees=' + branchesAgrees);
            return buildBrancheOptions(missionRtId, branchesAgrees);
        } catch (Exception e) {
            System.debug('Erreur getBranchePicklistValues: ' + e.getMessage());
            return new List<PicklistOption>();
        }
    }

    /** Alias LWC missionPortail — options filtre statut avec entrée « Tous ». */
    @AuraEnabled(cacheable=true)
    public static List<PicklistOption> getStatutOptions() {
        List<PicklistOption> result = new List<PicklistOption>();
        result.add(new PicklistOption('Tous les statuts', 'toutes'));
        for (PicklistOption opt : getStatutPicklistValues()) {
            result.add(opt);
        }
        return result;
    }

    /** Alias LWC missionPortail — options filtre branche avec entrée « Toutes ». */
    @AuraEnabled(cacheable=true)
    public static List<PicklistOption> getBrancheOptions() {
        List<PicklistOption> result = new List<PicklistOption>();
        result.add(new PicklistOption('Toutes les branches', 'toutes'));
        for (PicklistOption opt : getBranchePicklistValues()) {
            result.add(opt);
        }
        return result;
    }

    private static List<PicklistOption> buildBrancheOptions(
        Id          missionRtId,
        Set<String> branchesAgrees
    ) {
        List<PicklistOption> result = new List<PicklistOption>();
        Schema.DescribeSObjectResult objDesc = Schema.SObjectType.Mission__c;
        Schema.DescribeFieldResult fieldDesc = objDesc.fields.getMap().get('Branche__c').getDescribe();

        Integer rtIndex = -1;
        if (missionRtId != null) {
            List<Schema.RecordTypeInfo> rtInfos = objDesc.getRecordTypeInfos();
            for (Integer i = 0; i < rtInfos.size(); i++) {
                if (rtInfos[i].getRecordTypeId() == missionRtId) {
                    rtIndex = i;
                    break;
                }
            }
        }

        System.debug('>>> buildBrancheOptions - rtIndex=' + rtIndex + ', branchesAgrees=' + branchesAgrees);

        for (Schema.PicklistEntry entry : fieldDesc.getPicklistValues()) {
            if (!entry.isActive()) continue;
            String val = entry.getValue();

            if (rtIndex != -1) {
                String validFor = getValidFor(entry);
                if (!isValidForIndex(validFor, rtIndex)) {
                    System.debug('>>> buildBrancheOptions - REJET RT: ' + val);
                    continue;
                }
            }

            if (!branchesAgrees.isEmpty() && !branchesAgrees.contains(val)) {
                System.debug('>>> buildBrancheOptions - REJET agree: ' + val);
                continue;
            }

            System.debug('>>> buildBrancheOptions - AJOUT: ' + val);
            result.add(new PicklistOption(entry.getLabel(), val));
        }
        
        System.debug('>>> buildBrancheOptions - result final size=' + result.size());
        return result;
    }

    /* ══════════════════════════════════════════════════════
       HELPERS — Decodage picklist dependante (validFor)
       ══════════════════════════════════════════════════════ */

    private static String getValidFor(Schema.PicklistEntry entry) {
        String entryJson = JSON.serialize(entry);
        Map<String, Object> entryMap = (Map<String, Object>) JSON.deserializeUntyped(entryJson);
        return (String) entryMap.get('validFor');
    }

    private static Boolean isValidForIndex(String validFor, Integer index) {
        if (String.isBlank(validFor)) return false;
        Blob    decoded    = EncodingUtil.base64Decode(validFor);
        String  hexString  = EncodingUtil.convertToHex(decoded);
        Integer byteIndex  = index / 8;
        Integer bitIndex   = 7 - Math.mod(index, 8);
        if (byteIndex * 2 + 2 > hexString.length()) return false;
        String  byteHex    = hexString.substring(byteIndex * 2, byteIndex * 2 + 2);
        Integer byteVal    = hexStringToInt(byteHex);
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

    /* ══════════════════════════════════════════════════════
       UTILITAIRE — Branches agréées du compte connecté
       ══════════════════════════════════════════════════════ */

    private static Set<String> getBranchesAgreesCompte() {
        try {
            List<User> users = [
                SELECT AccountId 
                FROM User 
                WHERE Id = :UserInfo.getUserId() 
                LIMIT 1
            ];
            
            System.debug('>>> getBranchesAgreesCompte - User.AccountId=' + (users.isEmpty() ? null : users[0].AccountId));

            if (users.isEmpty() || users[0].AccountId == null) {
                return new Set<String>();
            }

            Account compte = [
                SELECT Branches__c
                FROM Account
                WHERE Id = :users[0].AccountId
                LIMIT 1
            ];

            System.debug('>>> getBranchesAgreesCompte - Account.Branches__c=' + compte.Branches__c);

            if (String.isBlank(compte.Branches__c)) {
                return new Set<String>();
            }

            Set<String> result = new Set<String>();
            for (String val : compte.Branches__c.split(';')) {
                String clean = val.trim();
                if (!String.isBlank(clean)) {
                    result.add(clean);
                }
            }
            
            System.debug('>>> getBranchesAgreesCompte - Set nettoyé=' + result);
            return result;

        } catch (Exception e) {
            System.debug('Erreur getBranchesAgreesCompte: ' + e.getMessage());
            return new Set<String>();
        }
    }

    /* ══════════════════════════════════════════════════════
       UTILITAIRE — DeveloperName depuis un RecordTypeId
       ══════════════════════════════════════════════════════ */

    private static String getRtDeveloperName(Id recordTypeId) {
        if (recordTypeId == null) return null;
        Map<Id, Schema.RecordTypeInfo> rtInfoById =
            Schema.SObjectType.Mission__c.getRecordTypeInfosById();
        Schema.RecordTypeInfo rtInfo = rtInfoById.get(recordTypeId);
        return rtInfo != null ? rtInfo.getDeveloperName() : null;
    }

    /* ══════════════════════════════════════════════════════
       5. getColorMapping
       ══════════════════════════════════════════════════════ */

    @AuraEnabled(cacheable=true)
    public static Map<String, String> getColorMapping() {
        try {
            Map<String, String> colorMap = new Map<String, String>();

            List<String> colors = new List<String>{
                '#0176d3', '#1b96ff', '#2e844a', '#5a2d9a', '#0e6655',
                '#fe9339', '#ffc85f', '#ffb81c', '#d4a5d6', '#7cb9e8',
                '#a8b8c8', '#7fb069', '#d97706', '#059669', '#7c3aed',
                '#0891b2', '#4f46e5', '#8b5cf6', '#06b6d4', '#14b8a6'
            };

            List<Schema.PicklistEntry> statutEntries =
                Mission__c.Statut__c.getDescribe().getPicklistValues();
            List<Schema.PicklistEntry> brancheEntries =
                Mission__c.Branche__c.getDescribe().getPicklistValues();

            Integer colorIndex = 0;

            for (Schema.PicklistEntry entry : statutEntries) {
                if (entry.isActive()) {
                    colorMap.put(
                        'statut_' + entry.getValue(),
                        colors[Math.mod(colorIndex, colors.size())]
                    );
                    colorIndex++;
                }
            }

            for (Schema.PicklistEntry entry : brancheEntries) {
                if (entry.isActive()) {
                    colorMap.put(
                        'branche_' + entry.getValue(),
                        colors[Math.mod(colorIndex, colors.size())]
                    );
                    colorIndex++;
                }
            }

            return colorMap;

        } catch (Exception e) {
            System.debug('Erreur getColorMapping: ' + e.getMessage());
            return new Map<String, String>();
        }
    }

    /* ══════════════════════════════════════════════════════
       5b. getPicklistLabels
       ══════════════════════════════════════════════════════ */

    @AuraEnabled(cacheable=true)
    public static Map<String, String> getPicklistLabels() {
        try {
            Id missionRtId = resolveMissionRecordTypeId();
            Set<String> branchesAgrees = getBranchesAgreesCompte();

            Schema.DescribeSObjectResult objDesc = Schema.SObjectType.Mission__c;
            Schema.DescribeFieldResult brancheDesc =
                objDesc.fields.getMap().get('Branche__c').getDescribe();
            Schema.DescribeFieldResult natureDesc =
                objDesc.fields.getMap().get('Nature_Mission__c').getDescribe();

            Integer rtIndex = -1;
            if (missionRtId != null) {
                List<Schema.RecordTypeInfo> rtInfos = objDesc.getRecordTypeInfos();
                for (Integer i = 0; i < rtInfos.size(); i++) {
                    if (rtInfos[i].getRecordTypeId() == missionRtId) {
                        rtIndex = i;
                        break;
                    }
                }
            }

            Map<String, String> labels = new Map<String, String>();
            List<String> branchesAutorisees = new List<String>();

            for (Schema.PicklistEntry e : brancheDesc.getPicklistValues()) {
                if (!e.isActive()) continue;
                String val = e.getValue();

                if (rtIndex != -1) {
                    if (!isValidForIndex(getValidFor(e), rtIndex)) continue;
                }

                if (!branchesAgrees.isEmpty() && !branchesAgrees.contains(val)) continue;

                labels.put('branche_' + val, e.getLabel());
                branchesAutorisees.add(val);
            }

            List<Schema.PicklistEntry> brancheEntries = brancheDesc.getPicklistValues();
            List<Schema.PicklistEntry> natureEntries  = natureDesc.getPicklistValues();

            for (String branche : branchesAutorisees) {
                Integer brancheIndex = -1;
                for (Integer i = 0; i < brancheEntries.size(); i++) {
                    if (brancheEntries[i].getValue() == branche) {
                        brancheIndex = i;
                        break;
                    }
                }
                if (brancheIndex == -1) continue;

                for (Schema.PicklistEntry ne : natureEntries) {
                    if (!ne.isActive()) continue;
                    if (isValidForIndex(getValidFor(ne), brancheIndex)) {
                        labels.put('nature_' + ne.getValue(), ne.getLabel());
                    }
                }
            }

            return labels;

        } catch (Exception e) {
            System.debug('Erreur getPicklistLabels: ' + e.getMessage());
            return new Map<String, String>();
        }
    }

    /* ══════════════════════════════════════════════════════
       6. getDisplayColumns
       ══════════════════════════════════════════════════════ */

    @AuraEnabled(cacheable=true)
    public static List<ColumnConfig> getDisplayColumns(String recordTypeName) {
        try {
            if (recordTypeName == null) {
                return getDefaultColumns();
            }

            List<MissionDisplayColumn__mdt> metadataConfigs = [
                SELECT MasterLabel, FieldName__c, Label__c, ApiName__c,
                       ColumnOrder__c, IsVisible__c
                FROM   MissionDisplayColumn__mdt
                WHERE  RecordType__c = :recordTypeName
                ORDER BY ColumnOrder__c ASC
            ];

            if (!metadataConfigs.isEmpty()) {
                List<ColumnConfig> columns = new List<ColumnConfig>();
                for (MissionDisplayColumn__mdt config : metadataConfigs) {
                    if (config.IsVisible__c) {
                        columns.add(new ColumnConfig(
                            config.FieldName__c,
                            config.Label__c,
                            config.ApiName__c
                        ));
                    }
                }
                if (!columns.isEmpty()) return columns;
            }

            if (recordTypeName.equalsIgnoreCase('avocat'))    return getAvocatColumns();
            if (recordTypeName.equalsIgnoreCase('expert_rd')) return getExpertRdColumns();
            return getDefaultColumns();

        } catch (Exception e) {
            System.debug('Erreur getDisplayColumns: ' + e.getMessage());
            return getDefaultColumns();
        }
    }

    private static List<ColumnConfig> getDefaultColumns() {
        return new List<ColumnConfig>{
            new ColumnConfig('Numero_mission', 'N° Mission',      'numeroMission'),
            new ColumnConfig('Branche',        'Branche',         'branche'),
            new ColumnConfig('Statut',         'Statut',          'statut'),
            new ColumnConfig('Date_nomination','Date nomination',  'dateNomination'),
            new ColumnConfig('Documents',      'Documents',       'documents'),
            new ColumnConfig('Messagerie',     'Messagerie',      'messagerie'),
            new ColumnConfig('Honoraires',     'Honoraires',      'honoraires')
        };
    }

    private static List<ColumnConfig> getAvocatColumns() {
        return new List<ColumnConfig>{
            new ColumnConfig('Numero_mission',   'N° Mission',       'numeroMission'),
            new ColumnConfig('Branche',          'Branche',          'branche'),
            new ColumnConfig('Statut',           'Statut',           'statut'),
            new ColumnConfig('Date_nomination',  'Date nomination',  'dateNomination'),
            new ColumnConfig('Numero_sinistre',  'N° Sinistre',      'sinistre'),
            new ColumnConfig('Reference_dossier','Référence Dossier','dossier'),
            new ColumnConfig('Documents',        'Documents',        'documents'),
            new ColumnConfig('Messagerie',       'Messagerie',       'messagerie')
        };
    }

    private static List<ColumnConfig> getExpertRdColumns() {
        return new List<ColumnConfig>{
            new ColumnConfig('Numero_mission',   'N° Mission',       'numeroMission'),
            new ColumnConfig('Branche',          'Branche',          'branche'),
            new ColumnConfig('Nature_Mission',   'Nature',           'natureMission'),
            new ColumnConfig('Statut',           'Statut',           'statut'),
            new ColumnConfig('Date_nomination',  'Date nomination',  'dateNomination'),
            new ColumnConfig('Numero_sinistre',  'N° Sinistre',      'sinistre'),
            new ColumnConfig('Documents',        'Documents',        'documents'),
            new ColumnConfig('Messagerie',       'Messagerie',       'messagerie'),
            new ColumnConfig('Honoraires',       'Honoraires',       'honoraires')
        };
    }

    /* ══════════════════════════════════════════════════════
       RESOLVE RecordType Mission — surcharges privées
       ══════════════════════════════════════════════════════ */

    private static Id resolveMissionRecordTypeId() {
        try {
            User currentUser = [
                SELECT Account.RecordType.DeveloperName
                FROM   User
                WHERE  Id = :UserInfo.getUserId()
                LIMIT  1
            ];
            System.debug('>>> resolveMissionRecordTypeId() - Account.RT.DeveloperName=' + (currentUser.Account != null ? currentUser.Account.RecordType.DeveloperName : null));
            
            if (currentUser.Account == null) return null;
            return resolveMissionRecordTypeId(
                currentUser.Account.RecordType.DeveloperName
            );
        } catch (Exception e) {
            System.debug('Erreur resolveMissionRecordTypeId(): ' + e.getMessage());
            return null;
        }
    }

    private static Id resolveMissionRecordTypeId(Id accountRecordTypeId) {
        try {
            System.debug('>>> resolveMissionRecordTypeId(Id) - accountRecordTypeId=' + accountRecordTypeId);
            if (accountRecordTypeId == null) return null;
            RecordType accountRt = [
                SELECT DeveloperName FROM RecordType
                WHERE Id = :accountRecordTypeId LIMIT 1
            ];
            System.debug('>>> resolveMissionRecordTypeId(Id) - accountRt.DeveloperName=' + (accountRt != null ? accountRt.DeveloperName : null));
            if (accountRt == null || String.isBlank(accountRt.DeveloperName)) return null;
            return resolveMissionRecordTypeId(accountRt.DeveloperName);
        } catch (Exception e) {
            System.debug('Erreur resolveMissionRecordTypeId(Id): ' + e.getMessage());
            return null;
        }
    }

    private static Id resolveMissionRecordTypeId(String accountRtDeveloperName) {
        try {
            System.debug('>>> resolveMissionRecordTypeId(String) - accountRtDeveloperName=' + accountRtDeveloperName);
            if (String.isBlank(accountRtDeveloperName)) return null;
            List<RecordType> missionRts = [
                SELECT Id, DeveloperName FROM RecordType
                WHERE SObjectType = 'Mission__c'
                AND   DeveloperName = :accountRtDeveloperName
                AND   IsActive = true
                LIMIT 1
            ];
            System.debug('>>> resolveMissionRecordTypeId(String) - missionRts trouvés=' + missionRts.size());
            if (!missionRts.isEmpty()) {
                System.debug('>>> resolveMissionRecordTypeId(String) - mission RT trouvé: ' + missionRts[0].Id + ' / ' + missionRts[0].DeveloperName);
            }
            return missionRts.isEmpty() ? null : missionRts[0].Id;
        } catch (Exception e) {
            System.debug('Erreur resolveMissionRecordTypeId(String): ' + e.getMessage());
            return null;
        }
    }

    private static Id resolveMissionRecordTypeId(Id accountRecordTypeId, String accountRtDeveloperName) {
        System.debug('>>> resolveMissionRecordTypeId(Id,String) - accountRecordTypeId=' + accountRecordTypeId + ', accountRtDeveloperName=' + accountRtDeveloperName);
        Id result = resolveMissionRecordTypeId(accountRecordTypeId);
        System.debug('>>> resolveMissionRecordTypeId(Id,String) - par ID=' + result);
        if (result == null) {
            result = resolveMissionRecordTypeId(accountRtDeveloperName);
            System.debug('>>> resolveMissionRecordTypeId(Id,String) - par String=' + result);
        }
        return result;
    }

    /* ══════════════════════════════════════════════════════
       WRAPPER CLASSES
       ══════════════════════════════════════════════════════ */

    public class MissionWrapper {
        @AuraEnabled public Id     Id;
        @AuraEnabled public String Numero_mission;
        @AuraEnabled public String Statut;
        @AuraEnabled public String Branche;
        @AuraEnabled public String Nature_Mission;
        @AuraEnabled public String Date_nomination;
        @AuraEnabled public String Numero_sinistre;
        @AuraEnabled public String Reference_dossier;
        @AuraEnabled public String Type_de_mission;

        public MissionWrapper(Mission__c m) {
            this.Id                = m.Id;
            this.Numero_mission    = m.Numero_mission__c;
            this.Statut            = m.Statut__c;
            
            this.Branche = MissionPortailController7.getPicklistLabel(
                Schema.SObjectType.Mission__c.fields.Branche__c.getPicklistValues(),
                m.Branche__c
            );
            
            this.Nature_Mission = MissionPortailController7.getPicklistLabel(
                Schema.SObjectType.Mission__c.fields.Nature_Mission__c.getPicklistValues(),
                m.Nature_Mission__c
            );
            
            this.Date_nomination   = m.Date_nomination__c != null
                                        ? String.valueOf(m.Date_nomination__c) : null;
            this.Numero_sinistre   = m.Numero_sinistre__c;
            this.Reference_dossier = m.Reference_dossier__c;
        }
    }

    public class PicklistOption {
        @AuraEnabled public String label;
        @AuraEnabled public String value;

        public PicklistOption(String label, String value) {
            this.label = label;
            this.value = value;
        }
    }

    public class ColumnConfig {
        @AuraEnabled public String fieldName;
        @AuraEnabled public String label;
        @AuraEnabled public String apiName;

        public ColumnConfig(String fieldName, String label, String apiName) {
            this.fieldName = fieldName;
            this.label     = label;
            this.apiName   = apiName;
        }
    }
    
    /* ══════════════════════════════════════════════════════
       HELPER — valeur API -> label
       ══════════════════════════════════════════════════════ */
       
    private static String getPicklistLabel(
        List<Schema.PicklistEntry> entries, 
        String apiValue
    ) {
        if (String.isBlank(apiValue)) return null;
        for (Schema.PicklistEntry e : entries) {
            if (e.getValue() == apiValue) {
                return e.getLabel();
            }
        }
        return apiValue;
    }
}