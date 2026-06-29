/**
 * Après INSERT Echange__c sur mission-phase (ParentId__c + Phase_Id__c) : replay API phase.
 */
public class MissionPhaseEchangeReplayTriggerHandler {

    public static void afterInsert(List<SObject> newRecords) {
        if (!MissionEchangeLocalService.isAvailable() || newRecords == null || newRecords.isEmpty()) {
            return;
        }
        if (Test.isRunningTest()) {
            return;
        }
        if (System.isFuture() || System.isBatch() || System.isQueueable() || System.isScheduled()) {
            return;
        }

        Set<Id> missionIds = new Set<Id>();
        for (SObject row : newRecords) {
            if (!MissionEchangeLocalService.shouldEnqueueOutboundReplay(row)) {
                continue;
            }
            Id mid = (Id) row.get('Mission__c');
            if (mid != null) {
                missionIds.add(mid);
            }
        }
        if (missionIds.isEmpty()) {
            return;
        }

        List<String> fields = new List<String>{ 'Id', 'ParentId__c' };
        if (MissionPhaseMessagingUtil.phaseFieldAvailable()) {
            fields.add(MissionPhaseMessagingUtil.PHASE_FIELD);
        }
        String q =
            'SELECT ' +
            String.join(fields, ', ') +
            ' FROM Mission__c WHERE Id IN :missionIds';
        Map<Id, Mission__c> byId = new Map<Id, Mission__c>(
            (List<Mission__c>) Database.queryWithBinds(
                q,
                new Map<String, Object>{ 'missionIds' => missionIds },
                AccessLevel.SYSTEM_MODE
            )
        );

        List<Id> phaseReplayIds = new List<Id>();
        for (Id mid : missionIds) {
            Mission__c m = byId.get(mid);
            if (m != null && MissionPhaseMessagingUtil.canUsePhaseMessaging(m)) {
                phaseReplayIds.add(mid);
            }
        }
        if (!phaseReplayIds.isEmpty()) {
            System.enqueueJob(new MissionPhaseMessageReplayQueueable(phaseReplayIds));
        }
    }
}
