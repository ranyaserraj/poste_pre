/**
 * DocumentController
 * Apex controller pour le composant LWC documentUploader.
 *
 * Méthodes :
 *  - getDocumentsParametrage(missionId)  : paramétrage filtré
 *  - getDocumentsMission(missionId)      : documents existants
 *  - createDocument(...)                 : crée Document__c en statut "En cours"
 *  - uploadToGED(...)                    : envoie vers Alfresco, met à jour Document__c
 *  - getDocumentContent(alfrescoId)      : récupère le fichier pour visualisation
 *
 * Paramètres GED externalisés dans GED_Config__mdt (enregistrement "Default").
 * Aucune valeur codée en dur.
 */
public without sharing class DocumentController {

    /* ══════════════════════════════════════════════════════
       1. PARAMÉTRAGE
    ══════════════════════════════════════════════════════ */
    @AuraEnabled(cacheable=true)
    public static List<Parametrage_Document__c> getDocumentsParametrage(Id missionId) {

        // Récupérer les champs de filtrage de la mission
        Mission__c mission = [
            SELECT Id, Branche__c, Type_Prestataire__c,
                   Nature_Mission__c, Type_de_mission__c
            FROM   Mission__c
            WHERE  Id = :missionId
            LIMIT  1
        ];

        // FIX : les clauses Branche__c et Type_Prestataire__c utilisent désormais
        // "OR ... IS NULL" pour ne pas bloquer le filtre si la valeur mission est null,
        // et pour remonter les paramétrages génériques sans branche/prestataire spécifié.
        return [
            SELECT Id,
                   Nom_Document__c,
                   Code_Document__c,
                   Categorie_Code__c,
                   Categorie_Label__c,
                   Branche__c,
                   Type_Prestataire__c,
                   Nature_Mission__c,
                   Type_Mission__c,
                   Type_Fichier__c,
                   Champs_A_Renseigner__c,
                   Direction__c,
                   Obligatoire__c,
                   Permission__c,
                   Is_Active__c,
                   Ordre__c,
                   Delai_Traitement__c
            FROM   Parametrage_Document__c
            WHERE  Is_Active__c        = true
              AND  Permission__c       = 'Write'
              AND  Direction__c        = 'Entrant'
              AND  (Branche__c         = :mission.Branche__c         OR Branche__c = NULL)
              AND  (Type_Prestataire__c= :mission.Type_Prestataire__c OR Type_Prestataire__c = NULL)
              AND  (Nature_Mission__c  = :mission.Nature_Mission__c  OR Nature_Mission__c = NULL)
              AND  (Type_Mission__c    = :mission.Type_de_mission__c OR Type_Mission__c = NULL)
            ORDER BY Nom_Document__c ASC
            /*ORDER BY Ordre__c ASC NULLS LAST*/
        ];
    }

    /* ══════════════════════════════════════════════════════
       2. DOCUMENTS EXISTANTS
    ══════════════════════════════════════════════════════ */
    @AuraEnabled(cacheable=true)
    public static List<Document__c> getDocumentsMission(Id missionId) {
        return [
            SELECT Id,
                   Parametrage_Document__c,
                   Statut__c,
                   ID_Alfresco__c,
                   Nom_Fichier__c,
                   Type_Fichier__c,
                   Code_Document__c,
                   Categorie__c,
                   Date_Upload__c,
                   Utilisateur_Upload__c,
                   Message_Erreur__c
            FROM   Document__c
            WHERE  Mission__c = :missionId
            ORDER  BY Date_Upload__c DESC
        ];
    }

    /* ══════════════════════════════════════════════════════
       3. CRÉATION Document__c — statut "En cours"
    ══════════════════════════════════════════════════════ */
    @AuraEnabled
    public static Id createDocument(
        Id     missionId,
        Id     parametrageId,
        String nomFichier,
        String typeFichier,
        String codeDocument,
        String categorieCode,
        String categorieLabel,
        String champsValues
    ) {
        Document__c doc = new Document__c(
            Mission__c              = missionId,
            Parametrage_Document__c = parametrageId,
            Statut__c               = 'En cours',
            Nom_Fichier__c          = nomFichier,
            Type_Fichier__c         = typeFichier,
            Code_Document__c        = codeDocument,
            Categorie__c            = categorieCode,
            Date_Upload__c          = System.now(),
            Utilisateur_Upload__c   = UserInfo.getUserId()
        );
        insert doc;
        return doc.Id;
    }

    /* ══════════════════════════════════════════════════════
       4. UPLOAD VERS LA GED (Alfresco)
          Payload exact du ticket :
          { file, typeDocument, category, categoryLabel }
    ══════════════════════════════════════════════════════ */
    @AuraEnabled
    public static String uploadToGED(
        Id     documentId,
        String base64Data,
        String fileName,
        String mimeType,
        String typeDocument,
        String category,
        String categoryLabel
    ) {
        // ── Lecture config GED depuis Custom Metadata ──
        GED_Config__mdt cfg      = GED_Config__mdt.getInstance('Default');
        String          endpoint = cfg.Endpoint_URL__c;
        String          token    = cfg.Auth_Token__c;

        // ── Construction payload JSON conforme au ticket ──
        Map<String, Object> payload = new Map<String, Object>{
            'file'          => base64Data,
            'typeDocument'  => typeDocument,
            'category'      => category,
            'categoryLabel' => categoryLabel
        };

        // ── Appel HTTP ──
        HttpRequest req = new HttpRequest();
        req.setEndpoint(endpoint + '/upload');
        req.setMethod('POST');
        req.setHeader('Authorization', 'Bearer ' + token);
        req.setHeader('Content-Type',  'application/json');
        req.setHeader('Accept',        'application/json');
        req.setBody(JSON.serialize(payload));
        req.setTimeout(120000);

        String alfrescoId;
        String statut = 'Erreur';
        String errMsg;

        try {
            HttpResponse res = new Http().send(req);

            if (res.getStatusCode() >= 200 && res.getStatusCode() < 300) {
                Map<String, Object> body =
                    (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
                // L'API retourne l'ID Alfresco — adapter la clé selon la spec réelle
                alfrescoId = String.valueOf(
                    body.get('id') != null ? body.get('id') : body.get('entry') != null
                        ? ((Map<String,Object>)body.get('entry')).get('id')
                        : null
                );
                statut = 'Succès';
            } else {
                errMsg = 'GED HTTP ' + res.getStatusCode() + ' : ' + res.getStatus();
            }
        } catch (Exception e) {
            errMsg = e.getMessage();
        }

        // ── Mise à jour Document__c ──
        update new Document__c(
            Id                    = documentId,
            Statut__c             = statut,
            ID_Alfresco__c        = alfrescoId,
            Message_Erreur__c     = errMsg,
            Date_Upload__c        = (statut == 'Succès') ? System.now() : null,
            Utilisateur_Upload__c = (statut == 'Succès') ? UserInfo.getUserId() : null
        );

        if (statut == 'Erreur') {
            throw new AuraHandledException(errMsg);
        }
        return alfrescoId;
    }

    /* ══════════════════════════════════════════════════════
       5. RÉCUPÉRATION DU CONTENU POUR VISUALISATION
    ══════════════════════════════════════════════════════ */
    @AuraEnabled
    public static Map<String, String> getDocumentContent(String alfrescoId) {
        GED_Config__mdt cfg      = GED_Config__mdt.getInstance('Default');
        String          endpoint = cfg.Endpoint_URL__c;
        String          token    = cfg.Auth_Token__c;

        HttpRequest req = new HttpRequest();
        req.setEndpoint(endpoint + '/nodes/' + alfrescoId + '/content?attachment=false');
        req.setMethod('GET');
        req.setHeader('Authorization', 'Bearer ' + token);
        req.setTimeout(30000);

        HttpResponse res = new Http().send(req);

        if (res.getStatusCode() == 200) {
            String mimeType = res.getHeader('Content-Type') != null
                ? res.getHeader('Content-Type')
                : 'application/octet-stream';
            String dataUrl  = 'data:' + mimeType + ';base64,'
                            + EncodingUtil.base64Encode(res.getBodyAsBlob());
            // Extraire le nom depuis Content-Disposition si présent
            String cdHeader = res.getHeader('Content-Disposition') != null
                ? res.getHeader('Content-Disposition') : '';
            String fileName = '';
            if (cdHeader.contains('filename=')) {
                fileName = cdHeader.substringAfter('filename=').replace('"','').trim();
            }
            return new Map<String, String>{
                'dataUrl'  => dataUrl,
                'mimeType' => mimeType,
                'fileName' => fileName
            };
        }

        throw new AuraHandledException(
            'Impossible de récupérer le document (HTTP ' + res.getStatusCode() + ')'
        );
    }
}