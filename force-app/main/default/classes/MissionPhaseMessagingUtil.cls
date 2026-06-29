/**
 * Utilitaires messagerie phase Avocat (Phase_Id__c sur Mission__c enfant).
 */
public without sharing class MissionPhaseMessagingUtil {

    public static final String PHASE_FIELD = 'Phase_Id__c';

    public static Boolean phaseFieldAvailable() {
        Map<String, Schema.SObjectField> fMap = Schema.SObjectType.Mission__c.fields.getMap();
        return fMap != null && fMap.containsKey(PHASE_FIELD);
    }

    public static Boolean isPhaseMissionRecord(Mission__c m) {
        return m != null && m.ParentId__c != null;
    }

    public static String resolveApiPhaseId(Mission__c m) {
        if (m == null || !phaseFieldAvailable()) {
            return null;
        }
        Object raw = m.get(PHASE_FIELD);
        if (raw == null) {
            return null;
        }
        if (raw instanceof Decimal) {
            Decimal d = (Decimal) raw;
            if (d == null) {
                return null;
            }
            return String.valueOf(d.longValue());
        }
        if (raw instanceof Long) {
            return String.valueOf(raw);
        }
        if (raw instanceof Integer) {
            return String.valueOf(raw);
        }
        String s = String.valueOf(raw).trim();
        if (String.isBlank(s)) {
            return null;
        }
        if (s.contains('.')) {
            try {
                return String.valueOf(Decimal.valueOf(s).longValue());
            } catch (Exception e) {
                return s;
            }
        }
        return s;
    }

    public static Boolean hasPhaseApiId(Mission__c m) {
        return String.isNotBlank(resolveApiPhaseId(m));
    }

    public static Boolean canUsePhaseMessaging(Mission__c m) {
        return isPhaseMissionRecord(m) && hasPhaseApiId(m);
    }

    public static String formatPhaseIdForDisplay(Mission__c m) {
        return resolveApiPhaseId(m);
    }
}
