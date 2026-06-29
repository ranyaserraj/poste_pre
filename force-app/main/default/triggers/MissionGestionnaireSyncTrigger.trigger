trigger MissionGestionnaireSyncTrigger on Mission__c(after insert, after update) {
    List<Id> ids = new List<Id>();
    for (Mission__c m : Trigger.new) {
        if (!MissionGestionnaireSyncService.shouldEnqueue(m)) {
            continue;
        }
        if (Trigger.isInsert) {
            ids.add(m.Id);
            continue;
        }
        // Mise à jour : relance si jamais synchronisée (ex. mapping CMDT ajouté après création)
        if (String.isBlank(m.Statut_API__c)) {
            ids.add(m.Id);
        }
    }
    if (!ids.isEmpty()) {
        System.enqueueJob(new MissionGestionnaireSyncQueueable(ids));
    }
}
