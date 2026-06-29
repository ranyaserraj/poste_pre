import { LightningElement, api, wire, track } from 'lwc';
import getMissionDetails from '@salesforce/apex/MissionMedecinController.getMissionDetails';
import getPersonnesImpliquees from '@salesforce/apex/MissionMedecinController.getPersonnesImpliquees';
import { CurrentPageReference } from 'lightning/navigation';
import {
  CANONICAL_MISSION_URL_PARAM,
  canonicalizeMissionUrl,
} from 'c/missionUrlUtils';

const TAB_DEFS = [
  { id: 'infos', label: 'Infos', icon: 'utility:info' },
  { id: 'persons', label: 'Personnes impliquées', icon: 'utility:people', badgeKey: 'persons', requiresPersonnesTab: true },
  { id: 'docs', label: 'Documents', icon: 'utility:attach', badgeKey: 'docs' },
  { id: 'msg', label: 'Messagerie', icon: 'utility:chat', badgeKey: 'msg' },
  { id: 'hon', label: 'Honoraires', icon: 'utility:moneybag' },
  { id: 'hist', label: 'Historique', icon: 'utility:clock' },
];

/** Ordre métier Path statut mission Médecin (indépendant de l’ordre picklist org). */
const MEDECIN_STATUT_PATH = [
  { value: 'Initiée', label: 'Initiée' },
  { value: 'Prise en charge', label: 'Prise en charge' },
  { value: 'Rejetée', label: 'Rejetée' },
  { value: 'En cours de traitement', label: 'En cours de traitement' },
  { value: 'Rapport envoyé', label: 'Rapport envoyé' },
  { value: 'Cloturee', label: 'Clôturée' },
];

function fieldMapFromPayload(fields) {
  const m = {};
  (fields || []).forEach((f) => {
    const raw = f.apiName;
    if (!raw) return;
    m[raw] = f;
    const lower = raw.toLowerCase();
    if (!m[lower]) m[lower] = f;
  });
  return m;
}

function pickField(map, apiNames) {
  for (let i = 0; i < apiNames.length; i++) {
    const k = apiNames[i];
    const f = map[k] || map[(k || '').toLowerCase()];
    if (f != null && f.value !== undefined && f.value !== '') {
      return f.value;
    }
  }
  return null;
}

function isValidSalesforceId(id) {
  if (id == null || typeof id !== 'string') return false;
  const s = id.trim().replace(/[^a-zA-Z0-9]/g, '');
  return /^[a-zA-Z0-9]{15}$/.test(s) || /^[a-zA-Z0-9]{18}$/.test(s);
}

/**
 * LWR / navigation : missionId peut être un tableau, une string, ou un objet
 * (state Builder). Ne jamais envoyer un objet brut à Apex (→ « Apex request is invalid »).
 */
function unwrapMissionIdCandidate(raw) {
  if (raw == null) return undefined;
  let v = raw;
  if (Array.isArray(v)) {
    v = v.length ? v[0] : undefined;
  }
  if (v == null || v === '') return undefined;
  if (typeof v === 'object') {
    const inner = v.c__missionId ?? v.missionId ?? v.c__recordId ?? v.recordId ?? v.id ?? v.value;
    if (inner != null && inner !== v) {
      return unwrapMissionIdCandidate(inner);
    }
    return undefined;
  }
  return v;
}

/** LWR / query string : c__missionId peut être un tableau ou un type inattendu. */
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
  return String(s || '')
    .trim()
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase();
}

/** Seul « Annulée » est exclu du path (détection sémantique, pas de liste de statuts). */
function isStatutAnnulee(displayOrApi) {
  const n = stripAccentsLower(displayOrApi);
  if (!n) {
    return false;
  }
  return n.includes('annul');
}

function normalizeStatutKey(s) {
  return stripAccentsLower(String(s || ''))
    .replace(/_/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function isStatutRejetee(displayOrApi) {
  const n = normalizeStatutKey(displayOrApi);
  return n.includes('rejet');
}

function stepMatchesStatus(step, candidateNorm) {
  if (!candidateNorm) return false;
  const keys = [step.value, step.label].map(normalizeStatutKey).filter(Boolean);
  return keys.some((k) => k === candidateNorm);
}

function resolveStatutPathIndex(sequence, statutApi, statutLabel) {
  if (!sequence || !sequence.length) {
    return -1;
  }
  const candidates = [statutApi, statutLabel]
    .filter((v) => v != null && String(v).trim() !== '' && String(v).trim() !== '—')
    .map((v) => normalizeStatutKey(v));
  if (!candidates.length) {
    return -1;
  }
  for (let i = 0; i < sequence.length; i++) {
    for (const c of candidates) {
      if (stepMatchesStatus(sequence[i], c)) {
        return i;
      }
    }
  }
  return -1;
}

function buildStatusPathState(sequence, statutApi, statutLabel) {
  const steps = (sequence || []).map((def) => ({
    key: def.value,
    label: def.label,
    value: def.value,
  }));

  if (!steps.length) {
    return { steps: [], currentStep: '', hasError: false };
  }

  const annulee =
    isStatutAnnulee(statutApi) || isStatutAnnulee(statutLabel);
  const rejetee =
    isStatutRejetee(statutApi) || isStatutRejetee(statutLabel);
  const idx = annulee
    ? -1
    : resolveStatutPathIndex(sequence, statutApi, statutLabel);

  const currentStep =
    idx >= 0 ? sequence[idx].value : steps[0].value;

  return {
    steps,
    currentStep,
    hasError: annulee || rejetee,
  };
}

/**
 * Mise en forme conditionnelle des lignes de champs (libellés FR / API).
 */
function decorateFieldRow(f) {
  const labelN = stripAccentsLower(f.label || '');
  const apiN = stripAccentsLower(f.key || '');
  const valRaw = String(f.value ?? '').trim();
  const valN = stripAccentsLower(valRaw);

  let rowClass = 'dm-field-row';
  let valClass = 'dm-field-val';

  const isSinistreNonOuvert =
    labelN.includes('sinistre') &&
    labelN.includes('non') &&
    labelN.includes('ouvert') &&
    (valN === 'oui' || valN === 'yes' || valN === 'true' || valN === 'vrai');

  if (isSinistreNonOuvert) {
    rowClass += ' dm-field-row--alert-yellow';
  }

  const isNaissance =
    labelN.includes('naissance') ||
    labelN.includes('date de naissance') ||
    labelN.includes('ne le') ||
    apiN.includes('naissance') ||
    apiN.includes('birth');

  if (isNaissance) {
    rowClass += ' dm-field-row--dob';
    valClass += ' dm-field-val--dob';
  }

  const isBlesse =
    labelN.includes('bless') ||
    labelN.includes('victime') ||
    labelN.includes('blesse') ||
    apiN.includes('blesse') ||
    apiN.includes('victime');

  if (isBlesse) {
    rowClass += ' dm-field-row--injury';
    valClass += ' dm-field-val--injury';
  }

  return {
    ...f,
    rowClass,
    valClass,
    showAlertIcon: isSinistreNonOuvert,
  };
}

/**
 * Priorité Experience : c__missionId avant missionId.
 * Sinon un ancien missionId reste dans l'URL et écrase la mission affichée.
 */
function resolveMissionIdFromSearchParams(params) {
  if (!params) {
    return undefined;
  }
  const canonical = normalizeMissionIdParam(params.get(CANONICAL_MISSION_URL_PARAM));
  if (canonical) {
    return canonical;
  }
  const mission = normalizeMissionIdParam(params.get('missionId'));
  if (mission) {
    return mission;
  }
  const cRecord = normalizeMissionIdParam(params.get('c__recordId'));
  if (cRecord) {
    return cRecord;
  }
  const record = normalizeMissionIdParam(params.get('recordId'));
  if (record) {
    return record;
  }
  return undefined;
}

function resolveTypeFromPayload(p) {
  const rawType = p?.type;
  let typeCode = String(p?.typeCode || '').trim().toUpperCase();
  let typeLabel = String(p?.typeLabel || '').trim();

  if (rawType && typeof rawType === 'object') {
    typeCode = String(rawType.code || rawType.value || typeCode || '').trim().toUpperCase();
    typeLabel = String(rawType.label || rawType.name || typeLabel || '').trim();
  }

  if (typeLabel.includes('{') && typeLabel.includes('code=')) {
    typeLabel = '';
  }
  if (typeCode.includes('{') && typeCode.includes('code=')) {
    typeCode = '';
  }

  if (!typeLabel && typeCode) {
    const map = { VICTIM: 'Victime', THIRD_PARTY: 'Tiers', WITNESS: 'Témoin' };
    typeLabel = map[typeCode] || typeCode;
  }
  if (!typeLabel) {
    typeLabel = 'Victime';
  }
  return { typeCode, typeLabel };
}

function buildPersonDisplayRow(p, index) {
  const prenom = (p.firstName || '').trim();
  const nom = (p.lastName || '').trim();
  const civ = (p.civility || '').trim();
  const { typeCode, typeLabel } = resolveTypeFromPayload(p);
  const initiales =
    ((prenom.charAt(0) || '') + (nom.charAt(0) || '')).toUpperCase() || '?';

  let typeKind = 'victime';
  if (typeCode === 'THIRD_PARTY' || stripAccentsLower(typeLabel).includes('tiers')) {
    typeKind = 'tiers';
  } else if (typeCode === 'WITNESS' || stripAccentsLower(typeLabel).includes('temoin')) {
    typeKind = 'temoin';
  } else if (stripAccentsLower(typeLabel).includes('assur')) {
    typeKind = 'assure';
  }

  const etat = (p.healthState || '').trim() || '—';
  const etatN = stripAccentsLower(etat);
  let etatClass = 'dm-personne-etat';
  if (etatN.includes('deced') || etatN.includes('decede')) {
    etatClass += ' dm-personne-etat--severe';
  } else if (etatN.includes('bless')) {
    etatClass += ' dm-personne-etat--warn';
  } else if (etatN.includes('indemne') || etatN.includes('non bless')) {
    etatClass += ' dm-personne-etat--ok';
  }

  const fullName = [civ, prenom, nom].filter(Boolean).join(' ') || '—';

  return {
    key: `person-${index}-${nom}-${prenom}`,
    initiales,
    fullName,
    typeLabel,
    dateNaissance: p.birthDate || '—',
    etatSante: etat,
    etatClass,
    typeBandClass: `dm-personne-band dm-personne-band--${typeKind}`,
    avatarClass: `dm-personne-avatar dm-personne-avatar--${typeKind}`,
    typeBadgeClass: `dm-personne-badge dm-personne-badge--${typeKind}`,
  };
}

/** Secours LWR : paramètres parfois absents de CurrentPageReference.state. */
function readMissionIdFromUrl() {
  const tryParse = (search) => {
    if (!search || search.length < 2) {
      return undefined;
    }
    const q = search.startsWith('?') ? search.slice(1) : search;
    let params;
    try {
      params = new URLSearchParams(q);
    } catch (e) {
      return undefined;
    }
    return resolveMissionIdFromSearchParams(params);
  };
  let m = tryParse(typeof window !== 'undefined' ? window.location.search : '');
  if (m) {
    return m;
  }
  const hash = typeof window !== 'undefined' ? window.location.hash || '' : '';
  const qi = hash.indexOf('?');
  if (qi >= 0) {
    m = tryParse(hash.slice(qi));
  }
  return m;
}

export default class DetailMissionMedecin extends LightningElement {
  _missionId;
  _recordId;
  _loadSeq = 0;

  @api showBackButton = false;
  @api backLabel = 'Retour aux missions';

  @api
  get missionId() {
    return this._missionId;
  }
  set missionId(value) {
    const next = normalizeMissionIdParam(value);
    const prev = this._missionId;
    if (next === prev) {
      return;
    }
    this._missionId = next;
    this._recordId = next || undefined;
    canonicalizeMissionUrl(next);

    if (!next) {
      this._resetEmptySelection();
      return;
    }
    this.isLoading = true;
    this.error = undefined;
    this.scheduleLoad();
  }

  /**
   * Record page Experience : synchronisé avec missionId pour éviter une messagerie
   * rattachée à une mission précédente encore en mémoire.
   */
  @api
  get recordId() {
    return this._recordId;
  }
  set recordId(value) {
    const next = normalizeMissionIdParam(value);
    if (next === this._recordId && next === this._missionId) {
      return;
    }
    this._recordId = next;
    if (!next) {
      return;
    }
    if (next !== this._missionId) {
      this.missionId = next;
    }
  }

  @track activeTab = 'infos';
  @track fields = [];
  @track missionTitle = '';
  @track subtitleText = '';
  @track badgeStatut = '';
  @track badgeBranche = '';
  @track badgeType = 'Médecin';
  @track summaryItems = [];
  @track leftCardFields = [];
  @track rightCardFields = [];
  @track statusPathSteps = [];
  @track pathCurrentStep = '';
  @track pathHasError = false;
  @track missionStatutCancelled = false;

  _statutPathSequence = [...MEDECIN_STATUT_PATH];
  _currentStatutApi = '';
  _currentStatutLabel = '';

  error;
  isLoading = true;
  messagingEnabled = false;
  messagingDisabledMessage =
    'Messagerie indisponible : mission non synchronisée avec le gestionnaire ou profil non éligible.';
  msgBadgeCount = 0;
  docsBadgeCount = 0;
  personsBadgeCount = 0;

  showPersonnesTab = false;
  @track personnes = [];
  @track personnesCount = 0;
  @track personnesLoading = false;
  @track personnesError;
  @track personnesSource = '';
  _personnesLoaded = false;

  get hasMissionId() {
    return !!this.effectiveMissionRecordId;
  }

  /** Id Mission__c unique (missionId + recordId toujours alignés). */
  get effectiveMissionRecordId() {
    return (
      normalizeMissionIdParam(this._missionId) ||
      normalizeMissionIdParam(this._recordId) ||
      undefined
    );
  }

  /** @deprecated utiliser effectiveMissionRecordId */
  get documentUploaderRecordId() {
    return this.effectiveMissionRecordId;
  }

  _rebuildStatusPathSteps() {
    const state = buildStatusPathState(
      this._statutPathSequence,
      this._currentStatutApi,
      this._currentStatutLabel
    );
    this.statusPathSteps = state.steps;
    this.pathCurrentStep = state.currentStep;
    this.pathHasError = state.hasError;
  }

  connectedCallback() {
    this._boundUrlMissionSync = this._syncMissionIdFromUrl.bind(this);
    if (typeof window !== 'undefined') {
      window.addEventListener('popstate', this._boundUrlMissionSync);
      window.addEventListener('hashchange', this._boundUrlMissionSync);
    }
    const fromUrl = readMissionIdFromUrl();
    if (fromUrl) {
      this.missionId = fromUrl;
      return;
    }
    if (normalizeMissionIdParam(this._missionId)) {
      this.scheduleLoad();
    } else {
      this.isLoading = false;
    }
  }

  disconnectedCallback() {
    if (this._boundUrlMissionSync && typeof window !== 'undefined') {
      window.removeEventListener('popstate', this._boundUrlMissionSync);
      window.removeEventListener('hashchange', this._boundUrlMissionSync);
    }
  }

  _syncMissionIdFromUrl() {
    const fromUrl = readMissionIdFromUrl();
    if (fromUrl && fromUrl !== this._missionId) {
      this.missionId = fromUrl;
    }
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
    if (normalized && normalized !== this._missionId) {
      this.missionId = normalized;
      return;
    }
    this._syncMissionIdFromUrl();
  }

  scheduleLoad() {
    const seq = ++this._loadSeq;
    queueMicrotask(() => {
      if (seq !== this._loadSeq) {
        return;
      }
      this.loadMissionDetails();
    });
  }

  async loadMissionDetails() {
    const id = normalizeMissionIdParam(this._missionId);
    if (!id) {
      this.isLoading = false;
      return;
    }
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
    this.fields = data.fields || [];
    const map = fieldMapFromPayload(this.fields);
    const prestataireName = data.prestataireName != null ? String(data.prestataireName) : null;
    const prestataireSpecialite = data.prestataireSpecialite != null ? String(data.prestataireSpecialite) : null;
    const missionBranche = data.missionBranche != null ? String(data.missionBranche) : null;
    const missionNature = data.missionNature != null ? String(data.missionNature) : null;
    const typePrestataire = data.typePrestataire != null ? String(data.typePrestataire) : null;

    this.showPersonnesTab = data.personnesTabEnabled === true;
    this._personnesLoaded = false;
    this.personnes = [];
    this.personnesCount = 0;
    this.personnesBadgeCount = 0;
    this.personnesError = undefined;
    this.personnesSource = '';
    if (this.activeTab === 'persons' && !this.showPersonnesTab) {
      this.activeTab = 'infos';
    }
    if (this.showPersonnesTab) {
      void this.loadPersonnesImpliquees();
    }

    const titleRaw =
      pickField(map, [
        'Numero_mission__c',
        'Numero_Mission__c',
        'NUMERO_MISSION__C',
        'Numero_de_mission__c',
      ]) ?? data.missionName;
    this.missionTitle =
      titleRaw != null && String(titleRaw).trim() !== '' ? fmt(titleRaw) : 'Mission';

    const nat = fmt(missionNature ?? pickField(map, ['Nature_Mission__c']));
    const br = fmt(missionBranche ?? pickField(map, ['Branche__c']));
    if (nat !== '—' && br !== '—') this.subtitleText = `${nat} — ${br}`;
    else if (nat !== '—') this.subtitleText = nat;
    else if (br !== '—') this.subtitleText = br;
    else this.subtitleText = '';

    const statutLabelRaw =
      data.missionStatut != null && String(data.missionStatut).trim() !== ''
        ? String(data.missionStatut).trim()
        : null;
    const statutApiRaw =
      data.missionStatutApi != null && String(data.missionStatutApi).trim() !== ''
        ? String(data.missionStatutApi).trim()
        : null;
    this.badgeStatut = fmt(statutLabelRaw ?? pickField(map, ['Statut__c']));

    this._currentStatutApi = statutApiRaw || '';
    this._currentStatutLabel =
      statutLabelRaw ||
      (this.badgeStatut !== '—' ? this.badgeStatut : '') ||
      pickField(map, ['Statut__c']) ||
      '';

    this.missionStatutCancelled =
      isStatutAnnulee(this._currentStatutApi) ||
      isStatutAnnulee(this._currentStatutLabel);
    this._rebuildStatusPathSteps();

    this.badgeBranche = fmt(missionBranche ?? pickField(map, ['Branche__c']));
    this.badgeType = typePrestataire && fmt(typePrestataire) !== '—' ? fmt(typePrestataire) : 'Médecin';

    const rawSummary = [
      { key: 'sum-prest', label: 'Prestataire', value: fmt(prestataireName), warn: false },
      { key: 'sum-type', label: 'Type', value: fmt(typePrestataire || 'Médecin'), warn: false },
      { key: 'sum-spec', label: 'Spécialité', value: fmt(prestataireSpecialite), warn: false },
      { key: 'sum-branch', label: 'Branche', value: fmt(missionBranche), warn: false },
      { key: 'sum-nature', label: 'Nature', value: fmt(missionNature), warn: false },
    ];
    this.summaryItems = rawSummary.map((row) => ({
      ...row,
      cellClass: row.warn ? 'dm-summary-item dm-summary-item--warn' : 'dm-summary-item',
    }));

    const missionTypePrest =
      data.missionTypePrestataire != null ? String(data.missionTypePrestataire) : '';
    const isAvocat =
      missionTypePrest.toLowerCase() === 'avocat' ||
      (typePrestataire && String(typePrestataire).toLowerCase() === 'avocat');
    const numeroMissionGm =
      data.numeroMissionGestionnaire != null && String(data.numeroMissionGestionnaire).trim() !== ''
        ? String(data.numeroMissionGestionnaire).trim()
        : data.externalMissionId != null && String(data.externalMissionId).trim() !== ''
          ? String(data.externalMissionId).trim()
          : null;

    this.messagingEnabled = data.messagingEnabled === true;
    if (isAvocat) {
      this.messagingEnabled = false;
      this.messagingDisabledMessage =
        'La messagerie par mission n\'est pas disponible pour le profil Avocat.';
    } else if (!this.messagingEnabled) {
      this.messagingDisabledMessage = numeroMissionGm
        ? 'Messagerie indisponible pour cette mission.'
        : 'Mission non synchronisée avec le gestionnaire : enregistrez un numeroMission (sync API) pour activer la messagerie.';
    } else {
      this.messagingDisabledMessage =
        'Messagerie indisponible pour cette mission.';
    }

    const unread = data.echangesNonLus;
    this.msgBadgeCount =
      unread != null && !Number.isNaN(Number(unread)) ? Math.max(0, Number(unread)) : 0;

    const list = [...this.fields];
    const mid = Math.ceil(list.length / 2);
    this.leftCardFields = list.slice(0, mid).map((f) =>
      decorateFieldRow({
        key: f.apiName,
        label: f.label,
        value: fmt(f.value),
      }),
    );
    this.rightCardFields = list.slice(mid).map((f) =>
      decorateFieldRow({
        key: f.apiName,
        label: f.label,
        value: fmt(f.value),
      }),
    );
  }

  _handleLoadError(error) {
    // eslint-disable-next-line no-console
    console.error('[detailMissionMedecin] getMissionDetails', JSON.stringify(error));
    const body = error?.body;
    let raw =
      (typeof body?.message === 'string' && body.message) ||
      error?.message ||
      'Impossible de charger la mission (droits, field set ou réseau).';
    if (Array.isArray(body)) {
      raw = body.map((x) => x?.message || String(x)).join(' ') || raw;
    }
    const lower = String(raw).toLowerCase();
    const platformInvalid =
      raw === 'The Apex request is invalid.' || lower.includes('apex request is invalid');
    this.error = platformInvalid
      ? 'Identifiant de mission invalide ou requête refusée par le serveur. Rouvrez la mission depuis « Mes missions » ou rechargez la page.'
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
    this.fields = [];
    this.leftCardFields = [];
    this.rightCardFields = [];
    this.summaryItems = [];
    this.missionTitle = '';
    this.subtitleText = '';
    this.badgeStatut = '';
    this.badgeBranche = '';
    this.badgeType = 'Médecin';
    this.statusPathSteps = [];
    this.pathCurrentStep = '';
    this.pathHasError = false;
    this.missionStatutCancelled = false;
    this._currentStatutApi = '';
    this._currentStatutLabel = '';
    this._statutPathSequence = [...MEDECIN_STATUT_PATH];
    this.showPersonnesTab = false;
    this.personnes = [];
    this.personnesCount = 0;
    this.personsBadgeCount = 0;
    this.personnesError = undefined;
    this._personnesLoaded = false;
  }

  get hasLeftFields() {
    return (this.leftCardFields || []).length > 0;
  }

  get hasRightFields() {
    return (this.rightCardFields || []).length > 0;
  }

  get showHeaderStatut() {
    const s = (this.badgeStatut || '').trim();
    return s.length > 0 && s !== '—';
  }

  get headerStatutClass() {
    if (this.missionStatutCancelled) {
      return 'dm-pill dm-pill--statut dm-pill--statut-cancel';
    }
    const n = stripAccentsLower(this.badgeStatut);
    if (n.includes('clotur')) {
      return 'dm-pill dm-pill--statut dm-pill--statut-done';
    }
    return 'dm-pill dm-pill--statut dm-pill--statut-live';
  }

  /** Chemin de statut (Statut__c) : plus de pill statut dupliquée dans l’en-tête. */
  get showStatusPath() {
    return (this.statusPathSteps || []).length > 0;
  }

  get showPathStatutLabel() {
    const s = (this.badgeStatut || '').trim();
    return s.length > 0 && s !== '—' && !this.missionStatutCancelled;
  }

  get showBrancheBadge() {
    return this.badgeBranche && this.badgeBranche !== '—';
  }

  get tabsNav() {
    return TAB_DEFS.filter((t) => !t.requiresPersonnesTab || this.showPersonnesTab).map((t) => {
      let badgeCount = 0;
      if (t.badgeKey === 'msg') badgeCount = this.msgBadgeCount;
      if (t.badgeKey === 'docs') badgeCount = this.docsBadgeCount;
      if (t.badgeKey === 'persons') badgeCount = this.personsBadgeCount;
      return {
        ...t,
        key: t.id,
        badgeCount,
        isActive: this.activeTab === t.id,
        tabClass: `dm-tab${this.activeTab === t.id ? ' dm-tab--active' : ''}`,
        showBadge: badgeCount > 0,
      };
    });
  }

  handleTabClick(event) {
    const id = event.currentTarget?.dataset?.id;
    if (!id) return;
    this.activeTab = id;
    if (id === 'persons' && this.showPersonnesTab && !this._personnesLoaded) {
      void this.loadPersonnesImpliquees();
    }
  }

  async loadPersonnesImpliquees() {
    const id = this.effectiveMissionRecordId;
    if (!id || !this.showPersonnesTab) {
      return;
    }
    this.personnesLoading = true;
    this.personnesError = undefined;
    try {
      const data = await getPersonnesImpliquees({ missionId: String(id) });
      const rows = Array.isArray(data?.persons) ? data.persons : [];
      this.personnes = rows.map((p, i) => buildPersonDisplayRow(p, i));
      this.personnesCount = this.personnes.length;
      this.personsBadgeCount = this.personnesCount;
      this.personnesSource = data?.source || '';
      this._personnesLoaded = true;
    } catch (e) {
      const body = e?.body;
      this.personnesError =
        (typeof body?.message === 'string' && body.message) ||
        e?.message ||
        'Impossible de charger les personnes impliquées.';
      this.personnes = [];
      this.personnesCount = 0;
      this.personsBadgeCount = 0;
    } finally {
      this.personnesLoading = false;
    }
  }

  handleBack() {
    this.dispatchEvent(new CustomEvent('back'));
  }

  get showInfos() {
    return this.activeTab === 'infos';
  }
  get showPersons() {
    return this.activeTab === 'persons';
  }
  get hasPersonnes() {
    return (this.personnes || []).length > 0;
  }

  get personnesSourceIsGestionnaire() {
    return this.personnesSource === 'gestionnaire';
  }
  get showDocs() {
    return this.activeTab === 'docs';
  }
  get showMsg() {
    return this.activeTab === 'msg';
  }
  get showHon() {
    return this.activeTab === 'hon';
  }
  get showHist() {
    return this.activeTab === 'hist';
  }
}
