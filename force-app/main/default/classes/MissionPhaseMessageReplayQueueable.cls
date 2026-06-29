/**
 * Resync asynchrone Echange__c phase Avocat vers API /missions/phases/{phaseId}/messages.
 */
public class MissionPhaseMessageReplayQueueable implements Queueable, Database.AllowsCallouts {

    private static final Integer PHASES_PER_RUN = 10;

    private final List<Id> phaseMissionIds;
    private final Integer startIndex;

    public MissionPhaseMessageReplayQueueable(List<Id> phaseMissionIds) {
        this(phaseMissionIds, 0);
    }

    private MissionPhaseMessageReplayQueueable(List<Id> phaseMissionIds, Integer startIndex) {
        this.phaseMissionIds = phaseMissionIds == null
            ? new List<Id>()
            : new List<Id>(phaseMissionIds);
        this.startIndex = startIndex == null || startIndex < 0 ? 0 : startIndex;
    }

    public void execute(QueueableContext context) {
        if (phaseMissionIds.isEmpty()) {
            return;
        }
        Integer endIdx = Math.min(startIndex + PHASES_PER_RUN, phaseMissionIds.size());
        for (Integer i = startIndex; i < endIdx; i++) {
            MissionPhaseMessageController.replayPendingForPhaseMission(phaseMissionIds[i]);
        }
        if (endIdx < phaseMissionIds.size()) {
            System.enqueueJob(new MissionPhaseMessageReplayQueueable(phaseMissionIds, endIdx));
        }
    }

    public static void enqueueForPhaseMission(Id phaseMissionId) {
        if (phaseMissionId == null) {
            return;
        }
        System.enqueueJob(
            new MissionPhaseMessageReplayQueueable(new List<Id>{ phaseMissionId })
        );
    }
}
