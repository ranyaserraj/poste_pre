# Messagerie Avocat par phase — intégration équipe

## Modèle

- **Mission mère** : `Mission__c` avec `ParentId__c` vide.
- **Phase** : autre `Mission__c` enfant (`ParentId__c` = mère).
- **`Phase_Id__c`** : identifiant gestionnaire (Number) après création de la phase.
- **`activePhaseId`** (UI `detailMissionAvocat`) : Id Salesforce de la **mission-phase** (`a0D...`).
- API : `GET/POST /missions/phases/{Phase_Id__c}/messages`.
- **`Echange__c.Mission__c`** : Id de la mission-phase (pas de lookup Phase séparé).

## Intégration HTML (équipe — ne pas modifier via le package messagerie standard)

Dans l’onglet Messagerie de `detailMissionAvocat`, remplacer le placeholder par :

```html
<template if:true={activePhaseId}>
  <c-mission-messagerie-phase
    phase-id={activePhaseId}
    record-id={activePhaseId}
  ></c-mission-messagerie-phase>
</template>
```

`activePhaseId` = Id Salesforce de la mission-phase sélectionnée.

## Gate

Si `Phase_Id__c` est vide : *« Phase non enregistrée côté gestionnaire… »* — la messagerie locale `Echange__c` reste possible, sans callout.

## Déploiement ciblé

Utiliser `manifest/deploy-messagerie-avocat-phase.xml` — **ne pas** redéployer `detailMissionAvocat`, `detailMissionClinique` ni les fiches détail équipe en bloc.

## Permission set

Assigner **`Portail_Avocat_Messagerie`** aux utilisateurs portail Avocat (en plus du profil existant).

## REST inbound (mock gestionnaire)

`POST /services/apexrest/portail/v1/missions/phases/{phaseId}/messages`

## Fichiers dédiés (ne pas confondre avec messagerie mission)

| Rôle | Fichiers |
|------|----------|
| Apex | `MissionPhaseMessageController`, `MissionPhaseMessagingUtil`, `MissionPhaseEchangeLocalService`, `MissionPhaseMessageReplayQueueable`, `MissionPhaseEchangeReplayTriggerHandler`, `MissionInboundPhaseMessageService`, `MissionInboundPhaseMessageApi` |
| Trigger | `EchangePhaseMissionReplay` |
| LWC | `missionMessageriePhase`, `echangeMissionPhase` |

La messagerie **mission** (`MissionMessageController`, `missionMessagerie`) refuse explicitement le profil Avocat ; utiliser uniquement les composants **phase** ci-dessus.
