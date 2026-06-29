/**
 * Assigne Portail_Prestataire_Messagerie aux utilisateurs portail actifs
 * (profils Portail* / Community) qui ne l'ont pas encore.
 */
PermissionSet ps = [
    SELECT Id
    FROM PermissionSet
    WHERE Name = 'Portail_Prestataire_Messagerie'
    LIMIT 1
];

Set<Id> already = new Set<Id>();
for (PermissionSetAssignment psa : [
    SELECT AssigneeId
    FROM PermissionSetAssignment
    WHERE PermissionSetId = :ps.Id
]) {
    already.add(psa.AssigneeId);
}

List<PermissionSetAssignment> toInsert = new List<PermissionSetAssignment>();
for (User u : [
    SELECT Id, Profile.Name
    FROM User
    WHERE IsActive = TRUE
      AND ContactId != NULL
      AND (
          Profile.Name LIKE 'Profil Portail%'
          OR Profile.Name LIKE 'Customer Community%'
      )
]) {
    if (!already.contains(u.Id)) {
        toInsert.add(
            new PermissionSetAssignment(
                AssigneeId = u.Id,
                PermissionSetId = ps.Id
            )
        );
    }
}

if (!toInsert.isEmpty()) {
    insert toInsert;
}
System.debug('Portail_Prestataire_Messagerie assigné à ' + toInsert.size() + ' utilisateur(s).');
