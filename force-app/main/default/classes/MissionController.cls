public with sharing class MissionController {

    @AuraEnabled
    public static List<Map<String, Object>> searchPolice(
        String numPolice, String raisonSociale) {

        String endpoint = 'callout:MissionAPI/polices/search?';
        List<String> params = new List<String>();
        if (!String.isBlank(numPolice)) {
            params.add('numeroPolice=' + EncodingUtil.urlEncode(numPolice, 'UTF-8'));
        }
        if (!String.isBlank(raisonSociale)) {
            params.add('raisonSociale=' + EncodingUtil.urlEncode(raisonSociale, 'UTF-8'));
        }
        endpoint += String.join(params, '&');

        HttpRequest req = new HttpRequest();
        req.setEndpoint(endpoint);
        req.setMethod('GET');
        req.setHeader('Content-Type', 'application/json');
        req.setTimeout(10000);

        HttpResponse res = new Http().send(req);

        if (res.getStatusCode() != 200) {
            throw new AuraHandledException(
                'Erreur API polices : ' + res.getStatusCode() + ' — ' + res.getBody()
            );
        }

        List<Map<String, Object>> polices = new List<Map<String, Object>>();
        List<Object> raw = (List<Object>) JSON.deserializeUntyped(res.getBody());
        for (Object item : raw) {
            Map<String, Object> p = (Map<String, Object>) item;
            polices.add(new Map<String, Object>{
                'numPolice'         => p.get('numeroPolice'),
                'raisonSociale'     => p.get('raisonSociale'),
                'codeIntermediaire' => p.get('codeIntermediaire'),
                'nomIntermediaire'  => p.get('nomIntermediaire'),
                'dateDebut'         => p.get('dateEffet'),
                'dateFin'           => p.get('dateEcheance'),
                'policeId'          => p.get('id')
            });
        }
        return polices;
    }

    @AuraEnabled
    public static List<Map<String, Object>> searchAdherent(
        String nom, String prenom,
        String cin, String numAffilie,
        String numPolice) {

        String endpoint = 'callout:MissionAPI/adherents/search?';
        List<String> params = new List<String>();
        if (!String.isBlank(numPolice)) {
            params.add('policeNumber=' + EncodingUtil.urlEncode(numPolice, 'UTF-8'));
        }
        if (!String.isBlank(nom)) {
            params.add('nom=' + EncodingUtil.urlEncode(nom, 'UTF-8'));
        }
        if (!String.isBlank(prenom)) {
            params.add('prenom=' + EncodingUtil.urlEncode(prenom, 'UTF-8'));
        }
        if (!String.isBlank(cin)) {
            params.add('cin=' + EncodingUtil.urlEncode(cin, 'UTF-8'));
        }
        if (!String.isBlank(numAffilie)) {
            params.add('numAffilie=' + EncodingUtil.urlEncode(numAffilie, 'UTF-8'));
        }
        endpoint += String.join(params, '&');

        HttpRequest req = new HttpRequest();
        req.setEndpoint(endpoint);
        req.setMethod('GET');
        req.setHeader('Content-Type', 'application/json');
        req.setTimeout(10000);

        HttpResponse res = new Http().send(req);

        if (res.getStatusCode() != 200) {
            throw new AuraHandledException(
                'Erreur API adhérents : ' + res.getStatusCode() + ' — ' + res.getBody()
            );
        }

        List<Map<String, Object>> adherents = new List<Map<String, Object>>();
        List<Object> raw = (List<Object>) JSON.deserializeUntyped(res.getBody());
        for (Object item : raw) {
            Map<String, Object> a = (Map<String, Object>) item;
            adherents.add(new Map<String, Object>{
                'nom'          => a.get('nom'),
                'prenom'       => a.get('prenom'),
                'cin'          => a.get('cin'),
                'numAffilie'   => a.get('numAffilie'),
                'dateNaissance'=> a.get('dateNaissance')
            });
        }
        return adherents;
    }

    @AuraEnabled
    public static String createMission(String numPolice, String numAffilie, String nomPatient, String prenomPatient, String cinPatient, String dateNaissance, String lienParente, String motifHospitalisation, String medecinTraitant, String dateHospitalisation, String codeINPE, String dateSurvenance) {
        try {
            Id clinicRTId = Schema.SObjectType.Mission__c.getRecordTypeInfosByDeveloperName().get('Clinique').getRecordTypeId();
            User currentUser = [SELECT ContactId FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
            Mission__c mission = new Mission__c();
            mission.RecordTypeId = clinicRTId;
            if (currentUser.ContactId != null) {
                Contact c = [SELECT AccountId FROM Contact WHERE Id = :currentUser.ContactId LIMIT 1];
                if (c.AccountId != null) mission.Prestataire__c = c.AccountId;
            }
            mission.Numero_police__c              = numPolice;
            mission.Numero_affilie__c             = numAffilie;
            mission.Nom_patient__c                = nomPatient;
            mission.Prenom_patient__c             = prenomPatient;
            mission.CIN_patient__c                = cinPatient;
            mission.Date_de_naissance_patient__c  = parseDate(dateNaissance);
            mission.Lien_de_parente__c            = lienParente;
            mission.Motif_d_hospitalisation__c    = motifHospitalisation;
            mission.Medecin_traitant__c           = medecinTraitant;
            mission.Date_hospitalisation__c       = parseDate(dateHospitalisation);
            mission.Date_survenance__c            = parseDate(dateSurvenance);
            mission.Branche__c                    = 'AT';
            mission.Type_de_mission__c            = 'Auto-missionnement';
            mission.Type_de_prestation__c         = 'Prémission';
            mission.Nature_Mission__c             = 'PC';
            mission.Statut__c                     = 'Initiée';
            insert mission;

            // Callout async après commit
        postMissionToBFF(
            mission.Id, numPolice, prenomPatient, nomPatient, dateNaissance, cinPatient,
            dateSurvenance, lienParente, motifHospitalisation, medecinTraitant, dateHospitalisation
        );

        return mission.Id;

        } catch (Exception e) {
            throw new AuraHandledException('Erreur création mission : ' + e.getMessage());
        }
    }

    @future(callout=true)
    public static void postMissionToBFF(Id missionId, String numPolice, String prenomPatient, String nomPatient, String dateNaissance, String cinPatient, String dateSurvenance, String lienParente, String motifHospitalisation, String medecinTraitant, String dateHospitalisation) {
        try {
            Map<String, String> lienParenteMap = new Map<String, String>{
                'Lui-même'    => 'LUI_MEME',
                'Conjoint(e)' => 'CONJOINT',
                'Enfant'      => 'ENFANT',
                'Père'        => 'PERE',
                'Mère'        => 'MERE',
                'Frère'       => 'FRERE_SOEUR',
                'Sœur'        => 'FRERE_SOEUR',
                'Autre'       => 'AUTRE'
            };
            String lienParenteBFF = lienParenteMap.containsKey(lienParente) ? lienParenteMap.get(lienParente) : 'AUTRE';

            Map<String, Object> person = new Map<String, Object>{
                'firstName'    => prenomPatient,
                'lastName'     => nomPatient,
                'birthDate'    => dateNaissance,
                'cin'          => cinPatient,
                'type'         => 'VICTIM',
                'idSalesforce' => missionId
            };

            Map<String, Object> payload = new Map<String, Object>{
                'nature'               => 'CARE_AND_SUPPORT',
                'sinistreType'         => 'AT',
                'policeNumber'         => numPolice,
                'occurrenceDate'       => dateSurvenance,
                'lienParente'          => lienParenteBFF,
                'motifHospitalisation' => motifHospitalisation,
                'medecinTraitant'      => medecinTraitant,
                'dateHospitalisation'  => dateHospitalisation,
                'persons'              => new List<Object>{ person }
            };

            HttpRequest req = new HttpRequest();
            req.setEndpoint('callout:MissionAPI/missions/self-missionning/at/clinique');
            req.setMethod('POST');
            req.setHeader('Content-Type', 'application/json');
            req.setTimeout(10000);
            req.setBody(JSON.serialize(payload));

            HttpResponse res = new Http().send(req);
            System.debug('=== BFF POST STATUS : ' + res.getStatusCode());
            System.debug('=== BFF POST BODY : ' + res.getBody());

            if (res.getStatusCode() == 200 || res.getStatusCode() == 201) {
                Map<String, Object> responseBody = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
                String numeroMission = (String) responseBody.get('numeroMission');
                if (String.isNotBlank(numeroMission)) {
                    Mission__c m = new Mission__c(Id = missionId);
                    m.Numero_mission2__c = numeroMission;
                    update m;
                }
            }

        } catch (Exception e) {
            System.debug('BFF POST erreur : ' + e.getMessage());
        }
    }

    @AuraEnabled(cacheable=true)
    public static Map<String, Object> getMissionDetails(Id missionId) {
        return new MissionDetailHelper().getDetails(missionId);
    }

    // ============================================================
    // HELPERS
    // ============================================================
    public static String getFieldSetName(String typePrestataire) {
        switch on typePrestataire {
            when 'Clinique'  { return 'FS_Clinique'; }
            when 'Medecin'   { return 'FS_Medecin'; }
            when 'Avocat'    { return 'FS_Avocat'; }
            when 'Expert'    { return 'FS_Expert'; }
            when 'Expert_RD' { return 'FS_Expert_RD'; }
            when 'Opticien'  { return 'FS_Opticien'; }
            when else {
                throw new AuraHandledException(
                    'Type prestataire non reconnu : ' + typePrestataire
                );
            }
        }
    }

    public static String getFieldSetNameMedecin(String branche, String natureMission) {
        if (String.isBlank(branche) || String.isBlank(natureMission)) {
            return 'FS_Medecin';
        }

        String b = normalizeKey(branche);
        String n = normalizeKey(natureMission);

        if (b == 'at') {
            if (n == 'controle medicale') return 'FS_Medecin_AT_controle';
            if (n == 'vacation') return 'FS_Medecin_AT_vacation';
            return 'FS_Medecin';
        }

        if (b == 'sante') {
            if (n == 'vacation sur site') return 'FS_Medecin_Sante_vacation_site';
            if (n == 'vacation sur siege') return 'FS_Medecin_Sante_vacation_siege';
            return 'FS_Medecin';
        }

        return 'FS_Medecin';
    }

    public static String normalizeKey(String s) {
        if (s == null) return '';
        String out = s.trim().toLowerCase();
        out = out.replace('é', 'e').replace('è', 'e').replace('ê', 'e').replace('ë', 'e');
        out = out.replace('à', 'a').replace('â', 'a');
        out = out.replace('î', 'i').replace('ï', 'i');
        out = out.replace('ô', 'o').replace('ö', 'o');
        out = out.replace('ù', 'u').replace('û', 'u').replace('ü', 'u');
        out = out.replace('ç', 'c');
        while (out.contains('  ')) out = out.replace('  ', ' ');
        return out;
    }

    private static Date parseDate(String dateStr) {
        if (String.isBlank(dateStr)) return null;
        try {
            return Date.valueOf(dateStr);
        } catch (Exception e) {
            throw new AuraHandledException('Format date invalide : ' + dateStr);
        }
    }

    // ============================================================
    // INNER CLASS without sharing
    // ============================================================
    private without sharing class MissionDetailHelper {

        Map<String, Object> getDetails(Id missionId) {

            List<String> headerFieldApiNames = new List<String>{
                'Statut__c',
                'Branche__c',
                'Type_de_mission__c',
                'Date_survenance__c',
                'Nature_Mission__c'
            };

            if (missionId == null) {
                throw new AuraHandledException('missionId requis');
            }

            // 1. Contact + Account
            User currentUser = [
                SELECT ContactId
                FROM User
                WHERE Id = :UserInfo.getUserId()
                LIMIT 1
            ];

            if (currentUser.ContactId == null) {
                throw new AuraHandledException('Utilisateur sans Contact associé');
            }

            Contact userContact = [
                SELECT AccountId
                FROM Contact
                WHERE Id = :currentUser.ContactId
                LIMIT 1
            ];

            if (userContact.AccountId == null) {
                throw new AuraHandledException('Utilisateur sans Account associé');
            }

            Id accountId = userContact.AccountId;

            // 2. Record Type + infos prestataire
            Map<String, Schema.SObjectField> accountFieldMap =
                Schema.SObjectType.Account.fields.getMap();
            List<String> accountFields = new List<String>{
                'Id', 'Name', 'RecordType.DeveloperName'
            };
            if (accountFieldMap.containsKey('SpecialiteMedecin__c')) {
                accountFields.add('SpecialiteMedecin__c');
            }
            if (accountFieldMap.containsKey('Specialite__c')) {
                accountFields.add('Specialite__c');
            }

            String accQuery = 'SELECT ' + String.join(accountFields, ', ') +
                ' FROM Account WHERE Id = :accountId LIMIT 1';
            Account prestataire = (Account) Database.query(accQuery);

            String typePrestataire = prestataire.RecordType?.DeveloperName;

            if (String.isBlank(typePrestataire)) {
                throw new AuraHandledException('Account sans Record Type');
            }

            // 3. Field Set name
            Mission__c ctx = [
                SELECT Branche__c, Nature_Mission__c
                FROM Mission__c
                WHERE Id = :missionId
                LIMIT 1
            ];

            String fieldSetName = typePrestataire == 'Medecin'
                ? MissionController.getFieldSetNameMedecin(ctx.Branche__c, ctx.Nature_Mission__c)
                : MissionController.getFieldSetName(typePrestataire);

            // 4. Charger Field Set
            Schema.FieldSet fs = Schema.SObjectType.Mission__c
                .fieldSets.getMap()
                .get(fieldSetName);

            if (fs == null) {
                throw new AuraHandledException('Field Set introuvable : ' + fieldSetName);
            }

            List<Schema.FieldSetMember> fsMembers = fs.getFields();

            if (fsMembers.isEmpty()) {
                throw new AuraHandledException('Field Set vide : ' + fieldSetName);
            }

            // 5. Champs à query
            Set<String> fieldPaths = new Set<String>{ 'Id', 'Name' };
            fieldPaths.addAll(headerFieldApiNames);
            for (Schema.FieldSetMember f : fsMembers) {
                fieldPaths.add(f.getFieldPath());
            }
            fieldPaths.add('Branche__c');
            fieldPaths.add('Nature_Mission__c');
            fieldPaths.add('Type_de_mission__c');
            fieldPaths.add('Date_nomination__c');
            fieldPaths.add('Date_echeance__c');
            fieldPaths.add('Date_convocation__c');
            fieldPaths.add('Specialite__c');

            // 6. Query
            String query = 'SELECT ' + String.join(new List<String>(fieldPaths), ', ') +
                           ' FROM Mission__c WHERE Id = :missionId LIMIT 1';

            List<Mission__c> missions = Database.query(query);

            if (missions.isEmpty()) {
                throw new AuraHandledException('Mission introuvable');
            }

            Mission__c mission = missions[0];

            // 7. Header fields
            Map<String, Schema.SObjectField> missionFieldMap =
                Schema.SObjectType.Mission__c.fields.getMap();

            List<Map<String, Object>> headerFields = new List<Map<String, Object>>();
            for (String apiName : headerFieldApiNames) {
                Schema.DescribeFieldResult dfr = missionFieldMap.get(apiName).getDescribe();
                headerFields.add(new Map<String, Object>{
                    'label'   => dfr.getLabel(),
                    'apiName' => apiName,
                    'value'   => mission.get(apiName)
                });
            }

            // 8. Detail fields + fields (compatibilité collègues)
            List<Map<String, Object>> detailFields = new List<Map<String, Object>>();
            List<Map<String, Object>> fields = new List<Map<String, Object>>();
            for (Schema.FieldSetMember f : fsMembers) {
                Schema.DescribeFieldResult dfr = Mission__c.SObjectType.getDescribe().fields.getMap().get(f.getFieldPath()).getDescribe();
                Object rawValue = mission.get(f.getFieldPath());
                Object displayValue = rawValue;
                
                if (dfr.getType() == Schema.DisplayType.Picklist && rawValue != null) {
                    Map<String, String> labels = getPicklistLabels(f.getFieldPath());
                    if (labels.containsKey((String) rawValue)) {
                        displayValue = labels.get((String) rawValue);
                    }
                }
                
                Map<String, Object> fieldData = new Map<String, Object>{
                    'label'   => f.getLabel(),
                    'apiName' => f.getFieldPath(),
                    'value'   => displayValue
                };
                detailFields.add(fieldData);
                fields.add(fieldData);
            }

            return new Map<String, Object>{
                'fields'               => fields,
                'headerFields'         => headerFields,
                'detailFields'         => detailFields,
                'missionName'          => mission.Name,
                'typePrestataire'      => typePrestataire,
                'prestataireName'      => prestataire.Name,
                'prestataireSpecialite' => (
                    accountFieldMap.containsKey('SpecialiteMedecin__c')
                        ? prestataire.get('SpecialiteMedecin__c')
                        : (accountFieldMap.containsKey('Specialite__c')
                            ? prestataire.get('Specialite__c')
                            : null)
                ),
                'missionBranche'       => mission.Branche__c,
                'missionNature'        => mission.Nature_Mission__c,
                'missionType'          => mission.Type_de_mission__c
            };
        }
    }
    @AuraEnabled(cacheable=true)
    public static Map<String, Object> getGateInfo() {
        User currentUser = [
            SELECT ContactId
            FROM User
            WHERE Id = :UserInfo.getUserId()
            LIMIT 1
        ];

        if (currentUser.ContactId == null) {
            return new Map<String, Object>{
                'accountId' => null,
                'accountRecordTypeDeveloperName' => null
            };
        }

        Contact userContact = [
            SELECT AccountId
            FROM Contact
            WHERE Id = :currentUser.ContactId
            LIMIT 1
        ];

        if (userContact.AccountId == null) {
            return new Map<String, Object>{
                'accountId' => null,
                'accountRecordTypeDeveloperName' => null
            };
        }

        Account acc = [
            SELECT RecordType.DeveloperName
            FROM Account
            WHERE Id = :userContact.AccountId
            LIMIT 1
        ];

        return new Map<String, Object>{
            'accountId' => userContact.AccountId,
            'accountRecordTypeDeveloperName' => acc.RecordType?.DeveloperName
        };
    }
    private static Map<String, String> getPicklistLabels(String fieldApiName) {
        Map<String, String> labels = new Map<String, String>();
        Schema.DescribeFieldResult dfr = Mission__c.SObjectType.getDescribe().fields.getMap().get(fieldApiName).getDescribe();
        for (Schema.PicklistEntry entry : dfr.getPicklistValues()) {
            labels.put(entry.getValue(), entry.getLabel());
        }
        return labels;
    }
}