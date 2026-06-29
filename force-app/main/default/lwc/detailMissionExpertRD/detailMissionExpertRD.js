import { LightningElement, api, wire, track } from 'lwc';
import getMissionDetails from '@salesforce/apex/MissionExpertController.getMissionDetails';
import getPicklistValues from '@salesforce/apex/MissionExpertController.getStatutPicklistValues';
import { CurrentPageReference } from 'lightning/navigation';

const TAB_DEFS = [
  { id: 'infos', label: 'Infos', icon: 'utility:info', badgeCount: 0 },
  { id: 'docs', label: 'Documents', icon: 'utility:attach', badgeCount: 0 },
  { id: 'msg', label: 'Messagerie', icon: 'utility:chat', badgeCount: 0 },
  { id: 'hon', label: 'Honoraires', icon: 'utility:moneybag', badgeCount: 0 },
  { id: 'hist', label: 'Historique', icon: 'utility:clock', badgeCount: 0 },
];

function isValidSalesforceId(id) {
  if (id == null || typeof id !== 'string') return false;
  const s = id.trim().replace(/[^a-zA-Z0-9]/g, '');
  return /^[a-zA-Z0-9]{15}$/.test(s) || /^[a-zA-Z0-9]{18}$/.test(s);
}

function unwrapMissionIdCandidate(raw) {
  if (raw == null) return undefined;
  let v = raw;
  if (Array.isArray(v)) v = v.length ? v[0] : undefined;
  if (v == null || v === '') return undefined;
  if (typeof v === 'object') {
    const inner = v.recordId ?? v.id ?? v.value ?? v.missionId ?? v.c__missionId;
    if (inner != null && inner !== v) return unwrapMissionIdCandidate(inner);
    return undefined;
  }
  return v;
}

function normalizeMissionIdParam(raw) {
  const v = unwrapMissionIdCandidate(raw);
  if (v == null || v === '') return undefined;
  const s = String(v).trim().replace(/[^a-zA-Z0-9]/g, '');
  return isValidSalesforceId(s) ? s : undefined;
}

function fmt(v) {
  if (v === null || v === undefined || v === '') return '—';
  if (typeof v === 'boolean') return v ? 'Oui' : 'Non';
  return String(v);
}

function stripAccentsLower(s) {
  return String(s || '').trim().normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
}

function isStatutAnnulee(val) {
  return stripAccentsLower(val).includes('annul');
}

function readMissionIdFromUrl() {
  const tryParse = (search) => {
    if (!search || search.length < 2) return undefined;
    const q = search.startsWith('?') ? search.slice(1) : search;
    try {
      const params = new URLSearchParams(q);
      const keys = ['c__missionId', 'missionId', 'c__recordId', 'recordId'];
      for (const k of keys) {
        const n = normalizeMissionIdParam(params.get(k));
        if (n) return n;
      }
    } catch (e) { return undefined; }
    return undefined;
  };
  let m = tryParse(typeof window !== 'undefined' ? window.location.search : '');
  if (m) return m;
  const hash = typeof window !== 'undefined' ? window.location.hash || '' : '';
  const qi = hash.indexOf('?');
  if (qi >= 0) m = tryParse(hash.slice(qi));
  return m;
}

export default class DetailMissionExpertRD extends LightningElement {
  _missionId;
  _recordId;
  _loadSeq = 0;
  _picklistValues = [];

  @api showBackButton = false;
  @api backLabel = 'Retour aux missions';

  @api
  get missionId() { return this._missionId; }
  set missionId(value) {
    const next = normalizeMissionIdParam(value);
    if (next === this._missionId) return;
    this._missionId = next;
    if (!next) { this._resetEmptySelection(); return; }
    this.isLoading = true;
    this.error = undefined;
    this.scheduleLoad();
  }

  @api
  get recordId() { return this._recordId; }
  set recordId(value) {
    const next = normalizeMissionIdParam(value);
    this._recordId = next;
    if (!this._missionId && next) this.missionId = next;
  }

  @track activeTab = 'infos';
  @track mission = null;
  @track summaryItems = [];
  @track statusPathSteps = [];
  @track missionStatutCancelled = false;

  error;
  isLoading = true;

  /* ── Picklist Statut depuis Apex ── */
  @wire(getPicklistValues)
  wiredPicklist({ data }) {
    if (data) {
      this._picklistValues = data;
      if (this.mission) this._buildStatusPath(this.mission.missionStatutApi);
    }
  }

  get hasMissionId() { return !!normalizeMissionIdParam(this._missionId); }
  get documentUploaderRecordId() { return normalizeMissionIdParam(this._missionId) || undefined; }

  connectedCallback() {
    if (!this._missionId) {
      const fromUrl = readMissionIdFromUrl();
      if (fromUrl) { this.missionId = fromUrl; return; }
    }
    if (normalizeMissionIdParam(this._missionId)) this.scheduleLoad();
    else this.isLoading = false;
  }

  @wire(CurrentPageReference)
  wiredPageRef(pageRef) {
    const state = pageRef?.state;
    const midRaw =
      state?.c__missionId ||
      state?.c__recordId ||
      state?.missionId ||
      state?.recordId;
    const normalized = normalizeMissionIdParam(midRaw);
    if (normalized && normalized !== this._missionId) this.missionId = normalized;
  }

  scheduleLoad() {
    const seq = ++this._loadSeq;
    queueMicrotask(() => {
      if (seq !== this._loadSeq) return;
      this.loadMissionDetails();
    });
  }

  async loadMissionDetails() {
    const id = normalizeMissionIdParam(this._missionId);
    if (!id) { this.isLoading = false; return; }
    this.isLoading = true;
    this.error = undefined;
    try {
      const data = await getMissionDetails({ missionId: String(id) });
      this._applyMissionData(data);
      this.error = undefined;
    } catch (e) {
      this._handleLoadError(e);
    } finally {
      this.isLoading = false;
    }
  }

  _applyMissionData(data) {
    this.mission = data;

    /* ── Vérification date de nomination dépassée ── */
    const nominationDepasse = data.dateNomination
      ? new Date(data.dateNomination) < new Date()
      : false;

    /* ── Compact layout summary ── */
    this.summaryItems = [
      { key: 'sum-prest',    label: 'Prestataire',       value: fmt(data.prestataireName) },
      { key: 'sum-type',     label: 'Type',   value: fmt(data.typePrestataire) },
      { key: 'sum-Mtype',    label: 'Type de mission',   value: fmt(data.typeMission) },
      { key: 'sum-branch',   label: 'Branche',           value: fmt(data.missionBranche) },
      { key: 'sum-nom',      label: 'Date Nomination',   value: fmt(data.dateNomination), isNomination: true },
      { key: 'sum-echeance', label: 'Délai Rapport',     value: fmt(data.dateEcheance),   isDelai: true },
      { key: 'sum-conv',     label: 'Convocation',       value: fmt(data.dateConvocation) },
    ].map(row => ({
      ...row,
      cellClass: row.isNomination
        ? (nominationDepasse ? 'dm-summary-item dm-summary-item--warn' : 'dm-summary-item')
        : row.isDelai
          ? (data.delaiDepasse ? 'dm-summary-item dm-summary-item--warn' : 'dm-summary-item')
          : 'dm-summary-item',
      valDdClass: row.isNomination
        ? (nominationDepasse ? 'dm-summary-val nomination-depasse' : 'dm-summary-val')
        : row.isDelai
          ? (data.delaiDepasse ? 'dm-summary-val delai-depasse' : 'dm-summary-val delai-ok')
          : 'dm-summary-val',
      // Icône warning triangle uniquement sur nomination dépassée
      showWarning: row.isNomination && nominationDepasse,
    }));

    /* ── Status path depuis picklist ── */
    this._buildStatusPath(data.missionStatutApi);
  }

  _buildStatusPath(statutApiValue) {
    const cancelled = isStatutAnnulee(statutApiValue || '');
    this.missionStatutCancelled = cancelled;

    if (!this._picklistValues || !this._picklistValues.length) {
      this.statusPathSteps = [];
      return;
    }

    const currentN = stripAccentsLower(statutApiValue || '');
    let currentIdx = -1;
    if (!cancelled) {
      currentIdx = this._picklistValues.findIndex(
        pv => stripAccentsLower(pv.value) === currentN || stripAccentsLower(pv.label) === currentN
      );
    }

    this.statusPathSteps = this._picklistValues.map((pv, i) => {
      let state = 'future';
      if (cancelled) state = 'muted';
      else if (currentIdx < 0) state = 'future';
      else if (i < currentIdx) state = 'past';
      else if (i === currentIdx) state = 'current';
      return {
        key: pv.value,
        label: pv.label,
        itemClass: `dm-step-item dm-step-item--${state}`,
        ariaCur: state === 'current' ? 'step' : undefined,
        showChevron: i < this._picklistValues.length - 1,
      };
    });
  }

  /* ── Getters template ── */
  get missionTitle() {
    if (!this.mission) return 'Mission';
    return fmt(/*this.mission.numeroMission || */this.mission.missionName);
  }

  get subtitleText() {
    if (!this.mission) return '';
    const nat = fmt(this.mission.missionNature);
    const br  = fmt(this.mission.missionBranche);
    if (nat !== '—' && br !== '—') return `${nat} — ${br}`;
    if (nat !== '—') return nat;
    if (br !== '—') return br;
    return '';
  }

  get showStatusPath() { return (this.statusPathSteps || []).length > 0; }

  get delaiClass() {
    return this.mission?.delaiDepasse ? 'delai-depasse' : 'delai-ok';
  }

  get tabsNav() {
    return TAB_DEFS.map(t => ({
      ...t,
      key: t.id,
      isActive: this.activeTab === t.id,
      tabClass: `dm-tab${this.activeTab === t.id ? ' dm-tab--active' : ''}`,
      showBadge: (t.badgeCount || 0) > 0,
    }));
  }

  handleTabClick(event) {
    const id = event.currentTarget?.dataset?.id;
    if (id) this.activeTab = id;
  }

  handleBack() { this.dispatchEvent(new CustomEvent('back')); }

  get showInfos() { return this.activeTab === 'infos'; }
  get showDocs()  { return this.activeTab === 'docs'; }
  get showMsg()   { return this.activeTab === 'msg'; }
  get showHon()   { return this.activeTab === 'hon'; }
  get showHist()  { return this.activeTab === 'hist'; }

  _handleLoadError(error) {
    console.error('[detailMissionExpertRD]', JSON.stringify(error));
    const body = error?.body;
    let raw = (typeof body?.message === 'string' && body.message) || error?.message || 'Impossible de charger la mission.';
    if (Array.isArray(body)) raw = body.map(x => x?.message || String(x)).join(' ') || raw;
    const lower = String(raw).toLowerCase();
    this.error = (raw === 'The Apex request is invalid.' || lower.includes('apex request is invalid'))
      ? 'Identifiant de mission invalide. Rouvrez la mission depuis « Mes missions ».'
      : raw;
    this._clearPayload();
  }

  _resetEmptySelection() {
    this._loadSeq += 1;
    this.isLoading = false;
    this.error = undefined;
    this._clearPayload();
  }

  _clearPayload() {
    this.mission = null;
    this.summaryItems = [];
    this.statusPathSteps = [];
    this.missionStatutCancelled = false;
  }
}