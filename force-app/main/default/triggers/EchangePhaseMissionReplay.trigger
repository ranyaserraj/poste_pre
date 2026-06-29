trigger EchangePhaseMissionReplay on Echange__c (after insert) {
    MissionPhaseEchangeReplayTriggerHandler.afterInsert(Trigger.new);
}
