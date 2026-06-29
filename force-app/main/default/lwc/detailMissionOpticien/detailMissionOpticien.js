import { LightningElement, track, wire, api } from 'lwc';
import { CurrentPageReference } from 'lightning/navigation';
import getMissionDetails from '@salesforce/apex/OpticienDetailController.getMissionDetails';

export default class DetailMissionOpticien extends LightningElement {

    @api missionId;

    @track activeTab   = 'infos';
    @track missionData = {};
    @track leftFields  = [];
    @track rightFields = [];
    @track isLoading   = false;
    @track error       = null;

    statusSteps = [
        { label: 'Initiée',         value: 'Initiee'         },
        { label: 'En cours',        value: 'En_cours'        },
        { label: 'Rapport attendu', value: 'Rapport_attendu' },
        { label: 'Rapport reçu',    value: 'Rapport_recu'    },
        { label: 'Clôturée',        value: 'Cloturee'        }
    ];

    @wire(CurrentPageReference)
    wiredPageRef(pageRef) {
        if (!pageRef?.state) return;
        const mid = pageRef.state.c__missionId || pageRef.state.missionId;
        if (mid && mid !== this.missionId) {
            this.missionId = mid;
            this.loadData();
        }
    }

    connectedCallback() {
        if (this.missionId) {
            this.loadData();
        }
    }

    async loadData() {
        if (!this.missionId) return;
        this.isLoading = true;
        this.error     = null;
        try {
            const data       = await getMissionDetails({ missionId: this.missionId });
            this.missionData = data;
            const mid        = Math.ceil((data.fields || []).length / 2);
            this.leftFields  = data.fields.slice(0, mid);
            this.rightFields = data.fields.slice(mid);
        } catch (e) {
            this.error = e.body?.message || e.message || 'Erreur inconnue';
        } finally {
            this.isLoading = false;
        }
    }

    get isReady()  { return !!this.missionId && !this.isLoading && !this.error; }
    get hasError() { return !!this.error; }

    handleTabClick(e) { this.activeTab = e.currentTarget.dataset.id; }

    // ── MODIFIÉ : ajout de l'onglet Acte d'Opticien ──
    get tabsNav() {
        return [
            { id: 'infos', label: 'Infos',           icon: 'utility:info'     },
            { id: 'acte',  label: "Acte d'Opticien", icon: 'utility:glasses'  },
            { id: 'docs',  label: 'Documents',        icon: 'utility:attach'   },
            { id: 'msg',   label: 'Messagerie',       icon: 'utility:chat'     },
            { id: 'hon',   label: 'Honoraires',       icon: 'utility:moneybag' },
            { id: 'hist',  label: 'Historique',       icon: 'utility:clock'    }
        ].map(t => ({
            ...t,
            cls: `dm-tab${this.activeTab === t.id ? ' dm-tab--active' : ''}`
        }));
    }

    get stepperSteps() {
        let passedCurrent = false;
        return this.statusSteps.map(step => {
            const isCurrent = step.value === this.missionData?.missionStatut;
            let cls;
            if (isCurrent) { cls = 'dm-step dm-step--active'; passedCurrent = true; }
            else { cls = passedCurrent ? 'dm-step dm-step--future' : 'dm-step dm-step--past'; }
            return { ...step, cls };
        });
    }

    get isInfos() { return this.activeTab === 'infos'; }
    get isActe()  { return this.activeTab === 'acte';  }  // ── NOUVEAU ──
    get isDocs()  { return this.activeTab === 'docs';  }
    get isMsg()   { return this.activeTab === 'msg';   }
    get isHon()   { return this.activeTab === 'hon';   }
    get isHist()  { return this.activeTab === 'hist';  }

    handleRetour() {
        window.history.back();
    }
}