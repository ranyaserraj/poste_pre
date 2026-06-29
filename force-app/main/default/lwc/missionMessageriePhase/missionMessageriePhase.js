import { LightningElement, api, wire } from 'lwc';
import getMessagingGate from '@salesforce/apex/MissionPhaseMessageController.getMessagingGate';

const DEFAULT_DISABLED_MESSAGE =
  'Messagerie indisponible pour cette phase.';

function normalizeId(val) {
  if (val == null || val === '') return '';
  const raw = Array.isArray(val) ? val[0] : val;
  const s = String(raw).trim();
  return /^[a-zA-Z0-9]{15,18}$/.test(s) ? s : '';
}

export default class MissionMessageriePhase extends LightningElement {
  @api recordId;
  @api phaseId;

  _parentOverridesEnabled = false;
  _parentOverridesDisabledMessage = false;
  _parentMessagingEnabled = false;
  _parentDisabledMessage = DEFAULT_DISABLED_MESSAGE;

  _gateMessagingEnabled = false;
  _gateDisabledMessage = DEFAULT_DISABLED_MESSAGE;
  _gateLoaded = false;

  @api
  get messagingEnabled() {
    return this._parentMessagingEnabled;
  }
  set messagingEnabled(value) {
    this._parentOverridesEnabled = true;
    this._parentMessagingEnabled = value === true;
  }

  @api
  get disabledMessage() {
    return this._parentDisabledMessage;
  }
  set disabledMessage(value) {
    if (value != null && String(value).trim() !== '') {
      this._parentOverridesDisabledMessage = true;
      this._parentDisabledMessage = String(value).trim();
    }
  }

  @wire(getMessagingGate, { phaseMissionId: '$wiredPhaseMissionId' })
  wiredGate({ data, error }) {
    if (this._parentOverridesEnabled) {
      return;
    }
    if (data) {
      this._gateMessagingEnabled = data.messagingEnabled === true;
      this._gateDisabledMessage =
        data.disabledMessage != null &&
        String(data.disabledMessage).trim() !== ''
          ? String(data.disabledMessage).trim()
          : DEFAULT_DISABLED_MESSAGE;
      this._gateLoaded = true;
      return;
    }
    if (error) {
      this._gateMessagingEnabled = false;
      this._gateDisabledMessage =
        error?.body?.message || DEFAULT_DISABLED_MESSAGE;
      this._gateLoaded = true;
    }
  }

  get wiredPhaseMissionId() {
    const id = this.activePhaseMissionId;
    return id || undefined;
  }

  get activePhaseMissionId() {
    return normalizeId(this.phaseId) || normalizeId(this.recordId);
  }

  get hasRecordId() {
    return !!this.activePhaseMissionId;
  }

  get effectiveMessagingEnabled() {
    if (this._parentOverridesEnabled) {
      return this._parentMessagingEnabled === true;
    }
    return this._gateMessagingEnabled === true;
  }

  get effectiveDisabledMessage() {
    if (this._parentOverridesDisabledMessage) {
      return this._parentDisabledMessage;
    }
    return this._gateDisabledMessage;
  }

  get showLoading() {
    return (
      this.hasRecordId &&
      !this._parentOverridesEnabled &&
      !this._gateLoaded
    );
  }

  get showChat() {
    return this.hasRecordId && this.effectiveMessagingEnabled;
  }

  get showDisabled() {
    if (!this.hasRecordId) {
      return false;
    }
    if (this._parentOverridesEnabled) {
      return !this.effectiveMessagingEnabled;
    }
    return this._gateLoaded && !this.effectiveMessagingEnabled;
  }
}
