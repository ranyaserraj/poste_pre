import { LightningElement, api, track, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getMissionDetail from '@salesforce/apex/DetailMissionAvocatController.getMissionDetail';
import getPhasesEnfants from '@salesforce/apex/DetailMissionAvocatController.getPhasesEnfants';
import getPhases from '@salesforce/apex/PhaseAvocatController.getPhases';
import getPersonnesConcernees from '@salesforce/apex/DetailMissionAvocatController.getPersonnesConcernees';
const STATUT_LABELS = {
    'Initiee'         : 'Initiée',
    'En_cours'        : 'En cours',
    'Rapport_recu'    : 'Rapport reçu',
    'Rapport_attendu' : 'Rapport attendu',
    'Cloturee'        : 'Clôturée',
    'Annulee'         : 'Annulée',
};

const STATUT_COLORS = {
    'Initiee'         : '#0176d3',
    'En_cours'        : '#fe9339',
    'Rapport_recu'    : '#2e844a',
    'Rapport_attendu' : '#5a2d9a',
    'Cloturee'        : '#2e844a',
    'Annulee'         : '#ba0517',
};

const DEGRE_LABELS = {
    '1ère instance' : '1ère instance',
    'Appel'         : "Cour d'appel",
    'Cassation'     : 'Cour de cassation',
};

function fmtDate(val) {
    if (!val) return '—';
    const [y, m, d] = val.split('-');
    return `${d}/${m}/${y}`;
}

const TAB_BASE   = 'dma-tab';
const TAB_ACTIVE = 'dma-tab dma-tab--active';

export default class DetailMissionAvocat extends LightningElement {

    @api missionId;

    @track isLoading     = true;
    @track hasError      = false;
    @track mission       = null;
    @track phases        = [];
    @track activePhaseId = null;
    @track activeTab     = 'documents';
    @track canAddPhase   = true;

    wiredPhasesResult;

    @track docsCount  = 0;
    @track msgsCount  = 0;
    @track instrCount = 0;
    @track honCount   = 0;
   @track personnes      = [];
    @track personnesCount = 0;
    connectedCallback() {
        if (!this.missionId) {
            const params = new URLSearchParams(window.location.search);
            const urlId  = params.get('c__missionId') || params.get('missionId');
            if (urlId) {
                this.missionId = urlId;
            } else {
                this.hasError  = true;
                this.isLoading = false;
            }
        }
    }

    @wire(getMissionDetail, { missionId: '$missionId' })
    wiredMission({ data, error }) {
        if (data) {
            this.mission   = data;
            this.isLoading = false;
            this.hasError  = false;
        } else if (error) {
            this.isLoading = false;
            this.hasError  = true;
            this.showToast('Erreur', 'Impossible de charger la mission', 'error');
        }
    }

@wire(getPhasesEnfants, { missionMereId: '$missionId' })
wiredPhases(result) {
    this.wiredPhasesResult = result;
    if (result.data) {
        this.phases = result.data.map((ph, idx) => this._enrichPhase(ph, idx, result.data.length));
        this._checkCanAddPhase();

        // ── Sélectionner la 1ère phase par défaut ──────────────────────────
        if (this.phases.length > 0 && !this.activePhaseId) {
            this.activePhaseId = this.phases[0].Id;
            this._refreshPhaseClasses();
        }
    } else if (result.error) {
        console.error('Erreur getPhasesEnfants:', result.error);
    }
}

    @wire(getPhases, { missionMereId: '$missionId' })
    wiredPhasesDirect({ data, error }) {
        if (error) console.error('Erreur getPhases:', error);
    }
@wire(getPersonnesConcernees, { missionId: '$missionId' })
wiredPersonnes({ data, error }) {
    if (data) {
        this.personnes = data.map(p => ({
            ...p,
            // Classes CSS dynamiques selon le type
            typeBandClass: this._getTypeBandClass(p.type),
            avatarClass: this._getAvatarClass(p.type),
            typeBadgeClass: this._getTypeBadgeClass(p.type),
            etatClass: this._getEtatClass(p.etatSante)
        }));
        this.personnesCount = data.length;
    } else if (error) {
        console.error('Erreur getPersonnesConcernees:', error);
    }
}
    // ── GETTERS ──

    get isReady()   { return !this.isLoading && !this.hasError && this.mission != null; }
    get hasPhases() { return this.phases.length > 0; }

    get statutLabel() {
        return this.mission ? (STATUT_LABELS[this.mission.Statut__c] || this.mission.Statut__c || '—') : '';
    }

    get bdotStyle() {
        const color = this.mission ? (STATUT_COLORS[this.mission.Statut__c] || '#706e6b') : '#706e6b';
        return `background:${color};`;
    }

    get dateNominationFmt() {
        return this.mission ? fmtDate(this.mission.Date_de_nomination__c) : '—';
    }

    get phasesCount() {
        const total = this.phases.length;
        return total + ' phase' + (total > 1 ? 's' : '');
    }

    get hasInstructionUrgente() { return false; }
    get phasesEnfants()         { return this.phases; }

    get activePhase() {
        if (!this.activePhaseId) return null;
        return this.phases.find(ph => ph.Id === this.activePhaseId) || null;
    }

    get activePhaseLabel() {
        if (!this.hasPhases)     return 'Aucune phase';
        if (!this.activePhaseId) return 'Sélectionnez une phase';
        const ph = this.activePhase;
        return ph ? ph.phaseLabel : '—';
    }

    get activePhaseMetaLine() {
        const ph = this.activePhase;
        if (!ph) return '';
        const parts = [];
        if (ph.Juridiction__c) parts.push(ph.Juridiction__c);
        return parts.join(' · ');
    }

    get activePhaseMissionId() {
        const ph = this.activePhase;
        return ph ? ph.Id : null;
    }

    get activePhaseNumDossier() {
        const ph = this.activePhase;
        return ph ? ph.Numero_de_dossier_tribunal__c : null;
    }

    get activePhaseStatusLabel() {
        if (!this.activePhaseId) return '';
        const ph = this.activePhase;
        return ph ? ph.statutLabel : '—';
    }

    get activePhaseStatusDot() {
        if (!this.activePhaseId) return '';
        const ph = this.activePhase;
        if (!ph) return '';
        const color = STATUT_COLORS[ph.Statut__c] || '#706e6b';
        return `background:${color};`;
    }
        get tabPersonnesClass() { 
        return this.activeTab === 'personnes' ? TAB_ACTIVE : TAB_BASE; 
    }
    get isTabPersonnes()    { return this.activeTab === 'personnes'; }
    get hasPersonnes()      { return this.personnes.length > 0; }
    _getTypeBandClass(type) {
    const map = {
        'Victime': 'dma-personne-type-band dma-personne-type-band--victime',
        'Assuré': 'dma-personne-type-band dma-personne-type-band--assure',
        'Tiers': 'dma-personne-type-band dma-personne-type-band--tiers',
        'Partie civile': 'dma-personne-type-band dma-personne-type-band--partie-civile'
    };
    return map[type] || 'dma-personne-type-band';
}

_getAvatarClass(type) {
    const map = {
        'Victime': 'dma-personne-avatar dma-personne-avatar--victime',
        'Assuré': 'dma-personne-avatar dma-personne-avatar--assure',
        'Tiers': 'dma-personne-avatar dma-personne-avatar--tiers',
        'Partie civile': 'dma-personne-avatar dma-personne-avatar--partie-civile'
    };
    return map[type] || 'dma-personne-avatar';
}

_getTypeBadgeClass(type) {
    const map = {
        'Victime': 'dma-personne-type-badge dma-personne-type-badge--victime',
        'Assuré': 'dma-personne-type-badge dma-personne-type-badge--assure',
        'Tiers': 'dma-personne-type-badge dma-personne-type-badge--tiers',
        'Partie civile': 'dma-personne-type-badge dma-personne-type-badge--partie-civile'
    };
    return map[type] || 'dma-personne-type-badge';
}

_getEtatClass(etat) {
    const map = {
        'Blessé': 'dma-personne-etat dma-personne-etat--blesse',
        'Décédé': 'dma-personne-etat dma-personne-etat--decede',
        'Non blessé': 'dma-personne-etat dma-personne-etat--non-blesse',
        'Indemne': 'dma-personne-etat dma-personne-etat--indemne'
    };
    return map[etat] || 'dma-personne-etat';
}
get phaseStatusSteps() {
const steps = [
    { key: 'Initiée',          label: 'Initiée' },
    { key: 'En_cours',         label: 'En cours' },
    { key: 'Rapport_attendu',  label: 'Rapport attendu' },
    { key: 'Rapport_recu',     label: 'Rapport reçu' },
    { key: 'Clôturée',         label: 'Clôturée' },
];

    const ph = this.activePhase;
    const currentKey = ph ? ph.Statut__c : null;
    const currentIdx = steps.findIndex(s => s.key === currentKey);

    // ── DEBUG : voir le statut actuel dans la console ──────────────────
    console.log('>>> phaseStatusSteps DEBUG');
    console.log('  activePhaseId :', this.activePhaseId);
    console.log('  phase object  :', ph);
    console.log('  Statut__c     :', currentKey);
    console.log('  currentIdx    :', currentIdx);
    console.log('  steps map     :');
    // ────────────────────────────────────────────────────────────────────

    const result = steps.map((s, idx) => {
        const isDone    = idx < currentIdx;
        const isCurrent = idx === currentIdx;
        const isPending = idx > currentIdx;
        const stepClass = isDone
            ? 'dma-step dma-step--done'
            : isCurrent
                ? 'dma-step dma-step--current'
                : 'dma-step dma-step--pending';
        const lineClass = idx < steps.length - 1
            ? (isDone ? 'dma-step-line dma-step-line--done' : 'dma-step-line')
            : '';

        const stepObj = {
            ...s,
            isDone,
            isCurrent,
            isPending,
            stepClass,
            lineClass,
            showLine: idx < steps.length - 1,
        };

        // log chaque étape
        console.log(`    [${idx}] ${s.label} → done:${isDone} current:${isCurrent} pending:${isPending} | class:"${stepClass}"`);

        return stepObj;
    });

    console.log('  <<< fin DEBUG');
    return result;
}

    // ── TABS ──

    get tabDocumentsClass()    { return this.activeTab === 'documents'    ? TAB_ACTIVE : TAB_BASE; }
    get tabMessagerieClass()   { return this.activeTab === 'messagerie'   ? TAB_ACTIVE : TAB_BASE; }
    get tabInstructionsClass() { return this.activeTab === 'instructions' ? TAB_ACTIVE : TAB_BASE; }
    get tabHonorairesClass()   { return this.activeTab === 'honoraires'   ? TAB_ACTIVE : TAB_BASE; }
    get tabHistoriqueClass()   { return this.activeTab === 'historique'   ? TAB_ACTIVE : TAB_BASE; }

    get isTabDocuments()    { return this.activeTab === 'documents'; }
    get isTabMessagerie()   { return this.activeTab === 'messagerie'; }
    get isTabInstructions() { return this.activeTab === 'instructions'; }
    get isTabHonoraires()   { return this.activeTab === 'honoraires'; }
    get isTabHistorique()   { return this.activeTab === 'historique'; }

    // ── HANDLERS ──

    handleSelectPhase(event) {
        const id = event.currentTarget.dataset.id;
        if (id) {
            this.activePhaseId = id;
            this.activeTab     = 'documents';
            this._refreshPhaseClasses();
        }
    }

    handleTabDocuments()    { this.activeTab = 'documents'; }
    handleTabMessagerie()   { this.activeTab = 'messagerie'; }
    handleTabInstructions() { this.activeTab = 'instructions'; }
    handleTabHonoraires()   { this.activeTab = 'honoraires'; }
    handleTabHistorique()   { this.activeTab = 'historique'; }

    handleRetour() {
        this.dispatchEvent(new CustomEvent('retour'));
    }

    handlePhaseCreated() {
        this._refreshPhases();
        this.showToast('Succès', 'Nouvelle phase créée avec succès', 'success');
    }
    handleTabPersonnes() { this.activeTab = 'personnes'; }
   handlePhaseUpdated(event) {
    const { phaseId } = event.detail;
    this.showToast('Succès', 'Phase modifiée avec succès', 'success');
    
    // Rafraîchir les données de la phase
    this._refreshPhases();
    
    // Optionnel : re-sélectionner la phase modifiée pour recharger ses données
    if (phaseId) {
        this.activePhaseId = phaseId;
    }
}
    // ── HELPERS ──

    _enrichPhase(ph, idx, total) {
        const phaseNum   = idx + 1;
        const degreLabel = DEGRE_LABELS[ph.Degre_de_tribunal__c] || ph.Degre_de_tribunal__c || 'Phase';
        const isActive   = this.activePhaseId === ph.Id;
        const isDone     = ph.Statut__c === 'Cloturee';
        const isLast     = idx === total - 1;

        const metaSubtitle = ph.Juridiction__c || '';

        return {
            ...ph,
            phaseLabel    : `P${phaseNum} \u2014 ${degreLabel}`,
            statutLabel   : STATUT_LABELS[ph.Statut__c] || ph.Statut__c || '—',
            isLast,
            metaSubtitle,
            numeroDossier : ph.Numero_de_dossier_tribunal__c,

            phaseClass  : 'dma-phase-item'   + (isActive ? ' dma-phase-item--active'   : isDone ? ' dma-phase-item--done'   : ''),
            dotClass    : 'dma-phase-dot'    + (isActive ? ' dma-phase-dot--active'    : isDone ? ' dma-phase-dot--done'    : ''),
            statusClass : 'dma-phase-status' + (isActive ? ' dma-phase-status--active' : isDone ? ' dma-phase-status--done' : ''),
        };
    }

    _refreshPhaseClasses() {
        this.phases = this.phases.map((ph, idx) => this._enrichPhase(ph, idx, this.phases.length));
    }

    _refreshPhases() {
        if (this.wiredPhasesResult) refreshApex(this.wiredPhasesResult);
    }

    _checkCanAddPhase() {
        this.canAddPhase = this.phases.length < 3;
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}