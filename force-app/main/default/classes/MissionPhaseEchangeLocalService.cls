/**
 * Historique Echange__c pour messagerie phase Avocat — délègue à MissionEchangeLocalService.
 */
public without sharing class MissionPhaseEchangeLocalService {

    public static Boolean isAvailable() {
        return MissionEchangeLocalService.isAvailable();
    }

    public static List<MissionPhaseMessageController.MessageDto> getMessages(Id phaseMissionSfId) {
        return toPhaseList(MissionEchangeLocalService.getMessages(phaseMissionSfId));
    }

    public static MissionPhaseMessageController.MessageDto createOutboundPending(
        Id phaseMissionSfId,
        String content,
        String tag
    ) {
        return toPhase(MissionEchangeLocalService.createOutboundPending(phaseMissionSfId, content, tag));
    }

    public static MissionPhaseMessageController.MessageDto createInboundSynced(
        Id phaseMissionSfId,
        String content,
        String tag,
        String senderName,
        Integer apiMessageId,
        String sentAtIso
    ) {
        return toPhase(
            MissionEchangeLocalService.createInboundSynced(
                phaseMissionSfId,
                content,
                tag,
                senderName,
                apiMessageId,
                sentAtIso
            )
        );
    }

    public static MissionPhaseMessageController.MessageDto getById(Id echangeId) {
        return toPhase(MissionEchangeLocalService.getById(echangeId));
    }

    public static MissionPhaseMessageController.MessageDto markSynced(Id echangeId, Integer apiMessageId) {
        return toPhase(MissionEchangeLocalService.markSynced(echangeId, apiMessageId));
    }

    public static void recordSyncAttemptFailure(Id echangeId, String errorMessage) {
        MissionEchangeLocalService.recordSyncAttemptFailure(echangeId, errorMessage);
    }

    public static void markRead(Id echangeId) {
        MissionEchangeLocalService.markRead(echangeId);
    }

    public static List<SObject> listOutboundPending(Id phaseMissionSfId) {
        return MissionEchangeLocalService.listOutboundPending(phaseMissionSfId);
    }

    public static Set<Id> listPhaseMissionIdsWithOutboundPending() {
        Set<Id> out = new Set<Id>();
        if (!isAvailable()) {
            return out;
        }
        for (Id mid : MissionEchangeLocalService.listMissionIdsWithOutboundPending()) {
            if (mid != null) {
                out.add(mid);
            }
        }
        return out;
    }

    public static Boolean hasArchivedInbound(
        Id phaseMissionSfId,
        MissionPhaseMessageController.MessageDto api
    ) {
        return MissionEchangeLocalService.hasArchivedInbound(phaseMissionSfId, toMission(api));
    }

    private static List<MissionPhaseMessageController.MessageDto> toPhaseList(
        List<MissionMessageController.MessageDto> src
    ) {
        List<MissionPhaseMessageController.MessageDto> out = new List<MissionPhaseMessageController.MessageDto>();
        if (src == null) {
            return out;
        }
        for (MissionMessageController.MessageDto row : src) {
            out.add(toPhase(row));
        }
        return out;
    }

    private static MissionPhaseMessageController.MessageDto toPhase(
        MissionMessageController.MessageDto src
    ) {
        if (src == null) {
            return null;
        }
        MissionPhaseMessageController.MessageDto dto = new MissionPhaseMessageController.MessageDto();
        dto.id = src.id;
        dto.sfExchangeId = src.sfExchangeId;
        dto.content = src.content;
        dto.senderName = src.senderName;
        dto.senderRole = src.senderRole;
        dto.sentAt = src.sentAt;
        dto.tag = src.tag;
        dto.isRead = src.isRead;
        dto.isMine = src.isMine;
        dto.deliveredToGestionnaire = src.deliveredToGestionnaire;
        dto.deliveryStatus = src.deliveryStatus;
        dto.deliveryError = src.deliveryError;
        return dto;
    }

    private static MissionMessageController.MessageDto toMission(
        MissionPhaseMessageController.MessageDto src
    ) {
        if (src == null) {
            return null;
        }
        MissionMessageController.MessageDto dto = new MissionMessageController.MessageDto();
        dto.id = src.id;
        dto.sfExchangeId = src.sfExchangeId;
        dto.content = src.content;
        dto.senderName = src.senderName;
        dto.senderRole = src.senderRole;
        dto.sentAt = src.sentAt;
        dto.tag = src.tag;
        dto.isRead = src.isRead;
        dto.isMine = src.isMine;
        dto.deliveredToGestionnaire = src.deliveredToGestionnaire;
        dto.deliveryStatus = src.deliveryStatus;
        dto.deliveryError = src.deliveryError;
        return dto;
    }
}
